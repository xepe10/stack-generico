-- =============================================================================
-- ANALYTICS (v2.1) – caja chica y mezcla de ítems/modificadores
-- =============================================================================

-- 15) Estado de cada fondo de caja chica
CREATE OR REPLACE VIEW analytics.v_petty_cash_status
WITH (security_invoker = true) AS
WITH pend AS (
    SELECT tenant_id, fund_id,
           sum(amount) FILTER (WHERE status = 'draft')    AS vales_borrador,
           sum(amount) FILTER (WHERE status = 'approved') AS vales_aprobados,
           count(*) FILTER (WHERE status IN ('draft','approved')) AS vales_pendientes_n,
           min(voucher_date) FILTER (WHERE status IN ('draft','approved')) AS vale_pendiente_mas_antiguo,
           sum(amount) FILTER (WHERE status IN ('draft','approved') AND NOT is_deductible) AS pendiente_no_deducible
      FROM fin.petty_cash_vouchers GROUP BY 1, 2
), lastc AS (
    SELECT DISTINCT ON (tenant_id, fund_id) tenant_id, fund_id, counted_at, counted_cash, expected_balance, difference, status
      FROM fin.petty_cash_counts ORDER BY tenant_id, fund_id, counted_at DESC
), openrep AS (
    SELECT DISTINCT ON (tenant_id, fund_id) tenant_id, fund_id, id, status, amount_replenished, replenishment_date
      FROM fin.petty_cash_replenishments WHERE status IN ('draft','approved')
     ORDER BY tenant_id, fund_id, replenishment_date DESC
)
SELECT f.tenant_id, f.id AS fund_id, f.name AS fondo, ma.name AS cuenta_dinero, e.full_name AS custodio,
       f.imprest_limit AS fondo_asignado,
       COALESCE(p.vales_borrador, 0)  AS vales_borrador,
       COALESCE(p.vales_aprobados, 0) AS vales_aprobados_por_reponer,
       COALESCE(p.vales_borrador, 0) + COALESCE(p.vales_aprobados, 0) AS vales_pendientes_total,
       COALESCE(p.vales_pendientes_n, 0) AS vales_pendientes_n,
       f.imprest_limit - COALESCE(p.vales_borrador, 0) - COALESCE(p.vales_aprobados, 0) AS efectivo_teorico,
       f.replenishment_threshold AS umbral_reposicion,
       (f.imprest_limit - COALESCE(p.vales_borrador, 0) - COALESCE(p.vales_aprobados, 0)) <= f.replenishment_threshold AS requiere_reposicion,
       p.vale_pendiente_mas_antiguo,
       c.counted_at AS ultimo_arqueo, c.counted_cash AS ultimo_arqueo_contado, c.difference AS ultimo_arqueo_diferencia, c.status AS ultimo_arqueo_estado,
       CASE WHEN c.counted_at IS NOT NULL THEN CURRENT_DATE - c.counted_at::date END AS dias_desde_arqueo,
       o.id AS reposicion_abierta_id, o.status AS reposicion_abierta_estado, o.amount_replenished AS reposicion_abierta_monto,
       CASE WHEN NOT f.is_active THEN 'INACTIVO'
            WHEN c.difference IS NOT NULL AND c.difference <> 0 AND c.status <> 'adjusted' THEN 'DIFERENCIA_SIN_AJUSTAR'
            WHEN (f.imprest_limit - COALESCE(p.vales_borrador, 0) - COALESCE(p.vales_aprobados, 0)) <= f.replenishment_threshold
                 AND o.id IS NULL THEN 'REPONER'
            WHEN (f.imprest_limit - COALESCE(p.vales_borrador, 0) - COALESCE(p.vales_aprobados, 0)) <= f.replenishment_threshold THEN 'REPOSICION_EN_CURSO'
            WHEN c.counted_at IS NULL OR c.counted_at < now() - make_interval(days => f.count_every_days) THEN 'ARQUEO_ATRASADO'
            ELSE 'OK' END AS semaforo
  FROM fin.petty_cash_funds f
  JOIN fin.money_accounts ma ON ma.tenant_id = f.tenant_id AND ma.id = f.money_account_id
  LEFT JOIN hr.employees e   ON e.tenant_id = ma.tenant_id AND e.id = ma.custodian_employee_id
  LEFT JOIN pend p   ON p.tenant_id = f.tenant_id AND p.fund_id = f.id
  LEFT JOIN lastc c  ON c.tenant_id = f.tenant_id AND c.fund_id = f.id
  LEFT JOIN openrep o ON o.tenant_id = f.tenant_id AND o.fund_id = f.id;

-- 16) Mezcla de ventas por ítem del menú y por modificador/extra (costeo y menu engineering).
--     tipo = ITEM (una fila por ítem y mes) o MODIFICADOR (una fila por ítem, mes y opción).
--     Costo teórico del ítem = receta activa más reciente (insumos + merma) / rendimiento;
--     el del modificador = costo promedio del producto × cantidad a descontar. Excluye órdenes anuladas.
CREATE OR REPLACE VIEW analytics.v_pos_item_mix_and_modifiers
WITH (security_invoker = true) AS
WITH rc AS (
    SELECT DISTINCT ON (r.tenant_id, r.menu_item_id) r.tenant_id, r.menu_item_id, r.id AS recipe_id, r.yield_qty
      FROM inv.recipes r WHERE r.is_active AND r.menu_item_id IS NOT NULL
     ORDER BY r.tenant_id, r.menu_item_id, r.version DESC, r.valid_from DESC
), recipe_cost AS (
    SELECT rc.tenant_id, rc.menu_item_id,
           sum(rl.quantity * (1 + rl.waste_pct / 100) * COALESCE(p.cost_avg, p.cost_standard, p.cost_last_purchase, 0)) / NULLIF(rc.yield_qty, 0) AS costo_unitario,
           bool_or(COALESCE(p.cost_avg, p.cost_standard, p.cost_last_purchase) IS NULL) AS costo_incompleto
      FROM rc
      JOIN inv.recipe_lines rl ON rl.tenant_id = rc.tenant_id AND rl.recipe_id = rc.recipe_id
      JOIN inv.products p ON p.tenant_id = rl.tenant_id AND p.id = rl.product_id
     GROUP BY rc.tenant_id, rc.menu_item_id, rc.yield_qty
), base AS (
    SELECT l.tenant_id, s.branch_id, date_trunc('month', s.business_date)::date AS mes, l.id AS line_id,
           l.menu_item_id, COALESCE(mi.name, l.description) AS item, mi.category, mi.item_kind,
           l.quantity, l.line_total, l.is_courtesy, l.combo_parent_line_id
      FROM pos.sale_lines l
      JOIN pos.sales s ON s.tenant_id = l.tenant_id AND s.id = l.sale_id AND s.status <> 'void'
      LEFT JOIN pos.menu_items mi ON mi.tenant_id = l.tenant_id AND mi.id = l.menu_item_id
), items AS (
    SELECT b.tenant_id, b.branch_id, b.mes, b.menu_item_id, b.item, b.category,
           sum(b.quantity) FILTER (WHERE b.combo_parent_line_id IS NULL) AS unidades,
           sum(b.quantity) FILTER (WHERE b.is_courtesy) AS unidades_cortesia,
           sum(b.line_total) AS ingresos_item,
           count(DISTINCT b.line_id) AS lineas,
           count(DISTINCT b.line_id) FILTER (WHERE EXISTS (SELECT 1 FROM pos.sale_line_modifiers x WHERE x.tenant_id = b.tenant_id AND x.sale_line_id = b.line_id)) AS lineas_con_modificador
      FROM base b GROUP BY 1, 2, 3, 4, 5, 6
), mods AS (
    SELECT b.tenant_id, b.branch_id, b.mes, b.menu_item_id, m.id AS modifier_id, g.name AS grupo, COALESCE(x.modifier_name, m.name) AS modificador,
           sum(x.quantity * b.quantity) AS veces, sum(x.line_delta_total * b.quantity) AS ingresos_extra,
           sum(x.quantity * b.quantity * COALESCE(m.inventory_qty, 0) * COALESCE(p.cost_avg, p.cost_standard, p.cost_last_purchase, 0)) AS costo_teorico,
           bool_or(m.product_id IS NOT NULL) AS descuenta_inventario,
           sum(x.quantity * b.quantity * m.inventory_qty) AS cantidad_inventario
      FROM base b
      JOIN pos.sale_line_modifiers x ON x.tenant_id = b.tenant_id AND x.sale_line_id = b.line_id
      JOIN pos.modifiers m ON m.tenant_id = x.tenant_id AND m.id = x.modifier_id
      JOIN pos.modifier_groups g ON g.tenant_id = m.tenant_id AND g.id = m.modifier_group_id
      LEFT JOIN inv.products p ON p.tenant_id = m.tenant_id AND p.id = m.product_id
     GROUP BY 1, 2, 3, 4, 5, 6, 7
)
SELECT i.tenant_id, i.branch_id, i.mes, 'ITEM'::text AS tipo, i.menu_item_id, i.item, i.category AS categoria,
       NULL::text AS grupo_modificador, NULL::text AS modificador,
       i.unidades, i.unidades_cortesia, i.ingresos_item AS ingresos,
       round(rcst.costo_unitario * i.unidades, 2) AS costo_teorico,
       round(i.ingresos_item - COALESCE(rcst.costo_unitario * i.unidades, 0), 2) AS margen,
       round(100 * (i.ingresos_item - COALESCE(rcst.costo_unitario * i.unidades, 0)) / NULLIF(i.ingresos_item, 0), 1) AS margen_pct,
       round(100.0 * i.lineas_con_modificador / NULLIF(i.lineas, 0), 1) AS pct_lineas_con_modificador,
       COALESCE(rcst.costo_incompleto, rcst.costo_unitario IS NULL) AS costo_incompleto,
       NULL::boolean AS descuenta_inventario, NULL::numeric AS cantidad_inventario
  FROM items i
  LEFT JOIN recipe_cost rcst ON rcst.tenant_id = i.tenant_id AND rcst.menu_item_id = i.menu_item_id
UNION ALL
SELECT m.tenant_id, m.branch_id, m.mes, 'MODIFICADOR', m.menu_item_id, COALESCE(mi.name, '(sin ítem)'), mi.category,
       m.grupo, m.modificador, m.veces, NULL, m.ingresos_extra, round(m.costo_teorico, 2),
       round(m.ingresos_extra - m.costo_teorico, 2),
       round(100 * (m.ingresos_extra - m.costo_teorico) / NULLIF(m.ingresos_extra, 0), 1),
       NULL, NULL::boolean,
       m.descuenta_inventario, round(m.cantidad_inventario, 4)
  FROM mods m
  LEFT JOIN pos.menu_items mi ON mi.tenant_id = m.tenant_id AND mi.id = m.menu_item_id;
