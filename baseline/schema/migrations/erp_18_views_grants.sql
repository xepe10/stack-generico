-- =============================================================================
-- ANALYTICS: vistas de solo lectura para agentes (respuestas de bajo costo en
-- tokens) y para el dashboard. security_invoker = true -> respetan el RLS del
-- usuario que consulta (cada negocio solo ve lo suyo).
-- =============================================================================

CREATE OR REPLACE FUNCTION analytics.dia_es(d date)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT (ARRAY['lunes','martes','miércoles','jueves','viernes','sábado','domingo'])[extract(isodow FROM d)::int]
$$;

-- 1) Venta diaria y consumo de licor al costo (lotes de jueves y lunes; reemplaza
--    Analitica > Resumen/Métricas/Consolidados). Marca FALTA cuando no hay dato y
--    ACUMULADO cuando el conteo de otra noche cubre ese día (kardex N+1).
CREATE OR REPLACE VIEW analytics.v_daily_sales_and_liquor
WITH (security_invoker = true) AS
WITH sales AS (
    SELECT sc.tenant_id, sc.branch_id, sc.business_date,
           sum(COALESCE(sc.system_total, sc.reported_total))            AS venta_total,
           sum(sc.reported_total)                                       AS venta_reportada,
           sum(sc.system_total)                                         AS venta_sistema,
           sum(COALESCE(sc.reported_card_total, sc.system_card))        AS venta_tarjeta,
           sum(COALESCE(sc.reported_cash_gtq, sc.system_cash))          AS venta_efectivo_gtq,
           sum(sc.reported_cash_usd)                                    AS venta_efectivo_usd,
           sum(sc.reported_card_tips)                                   AS propina_tarjeta,
           sum(sc.system_service_charge)                                AS recargo_servicio,
           sum(sc.cash_difference)                                      AS diferencia_caja,
           sum(sc.reported_vs_system_diff)                              AS diferencia_reportado_vs_sistema,
           sum(sc.guests_count)                                         AS asistentes,
           sum(sc.transactions_count)                                   AS transacciones,
           bool_or(sc.closing_kind = 'combined')                        AS cierre_combinado,
           min(sc.covers_from)                                          AS cierre_cubre_desde,
           max(sc.covers_to)                                            AS cierre_cubre_hasta,
           bool_and(sc.status IN ('validated','approved'))              AS cierres_validados
      FROM pos.shift_closings sc
     WHERE sc.status NOT IN ('superseded','rejected')
     GROUP BY sc.tenant_id, sc.branch_id, sc.business_date
), cons AS (
    SELECT dc.tenant_id, dc.branch_id, dc.business_date,
           sum(dc.cost_amount) FILTER (WHERE dc.family = 'licores')                 AS costo_licor,
           sum(dc.cost_amount) FILTER (WHERE dc.family <> 'total')                  AS costo_total_barras,
           max(array_length(dc.covered_dates, 1))                                   AS dias_cubiertos,
           max(dc.filter_date)                                                      AS fecha_filtro
      FROM inv.daily_consumption dc
     WHERE dc.coverage_status <> 'missing'
     GROUP BY dc.tenant_id, dc.branch_id, dc.business_date
), acc AS (
    SELECT DISTINCT dc.tenant_id, dc.branch_id, d AS covered_date, dc.business_date AS contado_en
      FROM inv.daily_consumption dc, unnest(dc.covered_dates) d
     WHERE d <> dc.business_date AND dc.coverage_status = 'accumulated'
), spine AS (
    SELECT tenant_id, branch_id, business_date FROM pos.business_days
    UNION SELECT tenant_id, branch_id, business_date FROM sales
    UNION SELECT tenant_id, branch_id, business_date FROM cons
    UNION SELECT tenant_id, branch_id, covered_date FROM acc
)
SELECT sp.tenant_id,
       sp.branch_id,
       b.name                                         AS sucursal,
       sp.business_date                               AS fecha,
       analytics.dia_es(sp.business_date)             AS dia,
       bd.status                                      AS estado_dia,
       s.venta_total, s.venta_tarjeta, s.venta_efectivo_gtq, s.venta_efectivo_usd,
       s.propina_tarjeta, s.recargo_servicio, s.diferencia_caja, s.diferencia_reportado_vs_sistema,
       s.asistentes, s.transacciones,
       CASE WHEN s.transacciones > 0 THEN round(s.venta_total / s.transacciones, 2) END AS ticket_promedio,
       c.costo_licor,
       c.costo_total_barras,
       CASE WHEN s.venta_total > 0 AND c.costo_licor IS NOT NULL
            THEN round(c.costo_licor / s.venta_total, 4) END                          AS pct_costo_licor,
       CASE WHEN s.venta_total IS NULL AND bd.status IN ('no_sales','venue_closed') THEN 'SIN_VENTA'
            WHEN s.venta_total IS NULL THEN 'FALTA'
            WHEN s.cierre_combinado THEN 'COMBINADO'
            WHEN NOT s.cierres_validados THEN 'PENDIENTE_VALIDAR'
            ELSE 'OK' END                                                              AS estado_venta,
       CASE WHEN c.costo_licor IS NOT NULL AND c.dias_cubiertos > 1 THEN 'ACUMULADO'
            WHEN c.costo_licor IS NOT NULL THEN 'OK'
            WHEN a.contado_en IS NOT NULL THEN 'EN_CONTEO_' || to_char(a.contado_en, 'YYYY-MM-DD')
            ELSE 'FALTA' END                                                           AS estado_licor,
       s.cierre_cubre_desde, s.cierre_cubre_hasta, c.fecha_filtro
  FROM spine sp
  JOIN platform.branches b   ON b.tenant_id = sp.tenant_id AND b.id = sp.branch_id
  LEFT JOIN pos.business_days bd ON bd.tenant_id = sp.tenant_id AND bd.branch_id = sp.branch_id AND bd.business_date = sp.business_date
  LEFT JOIN sales s ON s.tenant_id = sp.tenant_id AND s.branch_id = sp.branch_id AND s.business_date = sp.business_date
  LEFT JOIN cons  c ON c.tenant_id = sp.tenant_id AND c.branch_id = sp.branch_id AND c.business_date = sp.business_date
  LEFT JOIN acc   a ON a.tenant_id = sp.tenant_id AND a.branch_id = sp.branch_id AND a.covered_date = sp.business_date;

-- 2) Cruce lote de terminal ↔ liquidación LIQ POS ↔ crédito en banco
CREATE OR REPLACE VIEW analytics.v_pos_settlement_matching
WITH (security_invoker = true) AS
SELECT cb.tenant_id,
       cb.business_date                         AS fecha_operacion,
       t.terminal_code                          AS terminal,
       cb.batch_number                          AS lote,
       cb.total_amount                          AS bruto_lote,
       cs.settlement_ref                        AS ref_liquidacion,
       cs.bank_date                             AS fecha_banco,
       cs.gross_amount                          AS bruto_liq,
       cs.deductions_total                      AS retencion_comision,
       cs.net_amount                            AS neto_liq,
       CASE WHEN cs.gross_amount > 0 THEN round(cs.deductions_total / cs.gross_amount, 4) END AS pct_descuento,
       bm.credit                                AS credito_banco,
       (cs.bank_date - cb.business_date)        AS dias_desfase,
       cs.status                                AS estado_liq,
       CASE WHEN cs.id IS NULL                                        THEN 'SIN_LIQUIDACION'
            WHEN abs(cs.gross_amount - cb.total_amount) > 0.05        THEN 'BRUTO_DISTINTO'
            WHEN bm.id IS NULL                                        THEN 'SIN_MOVIMIENTO_BANCO'
            WHEN abs(bm.credit - cs.net_amount) > 0.05                THEN 'NETO_DISTINTO_BANCO'
            WHEN cs.status IN ('detected','pending_approval')         THEN 'PENDIENTE_OK_DUENO'
            ELSE 'CONCILIADO' END               AS resultado,
       cb.id AS card_batch_id, cs.id AS card_settlement_id, bm.id AS bank_movement_id, cb.shift_closing_id
  FROM pos.card_batches cb
  JOIN pos.terminals t ON t.tenant_id = cb.tenant_id AND t.id = cb.terminal_id
  LEFT JOIN LATERAL (
        SELECT s.* FROM bank.card_settlements s
         WHERE s.tenant_id = cb.tenant_id
           AND (s.card_batch_id = cb.id
                OR (s.card_batch_id IS NULL AND s.terminal_id = cb.terminal_id AND s.batch_number = cb.batch_number))
         ORDER BY (s.card_batch_id = cb.id) DESC NULLS LAST
         LIMIT 1) cs ON true
  LEFT JOIN bank.movements bm ON bm.tenant_id = cs.tenant_id AND bm.id = cs.bank_movement_id
UNION ALL
SELECT cs.tenant_id, cs.operation_date, t.terminal_code, cs.batch_number, NULL,
       cs.settlement_ref, cs.bank_date, cs.gross_amount, cs.deductions_total, cs.net_amount,
       CASE WHEN cs.gross_amount > 0 THEN round(cs.deductions_total / cs.gross_amount, 4) END,
       bm.credit, (cs.bank_date - cs.operation_date), cs.status,
       'LIQUIDACION_SIN_LOTE', NULL, cs.id, bm.id, cs.shift_closing_id
  FROM bank.card_settlements cs
  LEFT JOIN pos.terminals t ON t.tenant_id = cs.tenant_id AND t.id = cs.terminal_id
  LEFT JOIN bank.movements bm ON bm.tenant_id = cs.tenant_id AND bm.id = cs.bank_movement_id
 WHERE cs.card_batch_id IS NULL
   AND NOT EXISTS (SELECT 1 FROM pos.card_batches cb
                    WHERE cb.tenant_id = cs.tenant_id AND cb.terminal_id = cs.terminal_id
                      AND cb.batch_number = cs.batch_number);

-- 3) Pendientes de conciliación bancaria (lo que Bancos reporta cada noche)
CREATE OR REPLACE VIEW analytics.v_bank_reconciliation_pending
WITH (security_invoker = true) AS
WITH base AS (
    SELECT m.*, ba.account_number, ba.purpose
      FROM bank.movements m
      JOIN bank.bank_accounts ba ON ba.tenant_id = m.tenant_id AND ba.id = m.bank_account_id
)
SELECT tenant_id, 'MOVIMIENTO_SIN_CLASIFICAR'::text AS tipo, bank_account_id, account_number AS cuenta,
       posted_date AS fecha, reference AS referencia, description AS descripcion, amount AS monto,
       (CURRENT_DATE - posted_date) AS dias_abierto,
       'Clasificar (ACH/transferencia no identificada)'::text AS accion_sugerida, id AS bank_movement_id
  FROM base
 WHERE classification_status IN ('pending','needs_review') OR movement_type = 'unclassified'
UNION ALL
SELECT b.tenant_id, 'LIQ_SIN_REGISTRAR', b.bank_account_id, b.account_number, b.posted_date, b.reference,
       b.description, b.amount, (CURRENT_DATE - b.posted_date),
       'Crear liquidación LIQ POS y ligar a lote/cierre', b.id
  FROM base b
 WHERE b.movement_type = 'card_settlement'
   AND NOT EXISTS (SELECT 1 FROM bank.card_settlements cs WHERE cs.tenant_id = b.tenant_id AND cs.bank_movement_id = b.id)
UNION ALL
SELECT cs.tenant_id, 'LIQ_PENDIENTE_OK', cs.bank_account_id, ba.account_number, COALESCE(cs.bank_date, cs.operation_date),
       cs.settlement_ref, 'Lote ' || COALESCE(cs.batch_number, '?') || ' op ' || cs.operation_date::text,
       cs.net_amount, (CURRENT_DATE - COALESCE(cs.bank_date, cs.operation_date)),
       'Pedir OK del dueño para pasar a Caja', cs.bank_movement_id
  FROM bank.card_settlements cs
  JOIN bank.bank_accounts ba ON ba.tenant_id = cs.tenant_id AND ba.id = cs.bank_account_id
 WHERE cs.status IN ('detected','pending_approval')
UNION ALL
SELECT b.tenant_id, 'DEPOSITO_SIN_CIERRE', b.bank_account_id, b.account_number, b.posted_date, b.reference,
       b.description, b.amount, (CURRENT_DATE - b.posted_date),
       'Ligar depósito de efectivo a cierre(s) de caja', b.id
  FROM base b
 WHERE b.movement_type = 'cash_deposit'
   AND NOT EXISTS (SELECT 1 FROM pos.cash_deposits d WHERE d.tenant_id = b.tenant_id AND d.bank_movement_id = b.id)
UNION ALL
SELECT b.tenant_id, 'SIN_CONTABILIZAR', b.bank_account_id, b.account_number, b.posted_date, b.reference,
       b.description, b.amount, (CURRENT_DATE - b.posted_date),
       'Registrar en el libro de transacciones', b.id
  FROM base b
 WHERE b.classification_status IN ('auto','confirmed')
   AND b.movement_type <> 'unclassified'
   AND NOT EXISTS (SELECT 1 FROM fin.transactions tx
                    WHERE tx.tenant_id = b.tenant_id AND tx.bank_movement_id = b.id AND tx.status <> 'void');

-- 4) Calidad de inventario: costos anómalos (Q0.01), SKU sin categoría, bajo mínimo
CREATE OR REPLACE VIEW analytics.v_inventory_outliers_and_low_stock
WITH (security_invoker = true) AS
WITH cat_stats AS (
    SELECT tenant_id, category_id,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY cost_avg) AS mediana_costo,
           count(*) AS n
      FROM inv.products
     WHERE is_active AND cost_avg > 0.01 AND category_id IS NOT NULL
     GROUP BY tenant_id, category_id
), latest_stock AS (
    SELECT DISTINCT ON (tenant_id, product_id)
           tenant_id, product_id, sum(quantity) OVER (PARTITION BY tenant_id, product_id, as_of) AS stock, as_of
      FROM inv.stock_levels
     ORDER BY tenant_id, product_id, as_of DESC
), flags AS (
    SELECT p.tenant_id, p.id AS product_id, p.sku, p.name AS producto, c.name AS categoria, c.family AS familia,
           p.cost_avg AS costo_promedio, p.cost_last_purchase AS costo_ultima_compra,
           cs.mediana_costo, ls.stock, p.min_stock AS stock_minimo, ls.as_of AS stock_al,
           array_remove(ARRAY[
             CASE WHEN p.cost_avg IS NULL OR p.cost_avg <= 0.01 THEN 'COSTO_CERO_O_MINIMO' END,
             CASE WHEN cs.n >= 3 AND p.cost_avg > 0.01 AND p.cost_avg < cs.mediana_costo * 0.2 THEN 'COSTO_MUY_BAJO_VS_CATEGORIA' END,
             CASE WHEN cs.n >= 3 AND p.cost_avg > cs.mediana_costo * 5 THEN 'COSTO_MUY_ALTO_VS_CATEGORIA' END,
             CASE WHEN p.cost_last_purchase > 0 AND p.cost_avg > 0.01
                       AND (p.cost_avg / p.cost_last_purchase NOT BETWEEN 0.5 AND 2) THEN 'PROMEDIO_VS_ULTIMA_COMPRA' END,
             CASE WHEN p.category_id IS NULL THEN 'SIN_CATEGORIA' END,
             CASE WHEN p.cost_quality_flag <> 'ok' THEN 'MARCADO_' || upper(p.cost_quality_flag) END,
             CASE WHEN ls.stock < 0 THEN 'STOCK_NEGATIVO' END,
             CASE WHEN p.min_stock IS NOT NULL AND ls.stock IS NOT NULL AND ls.stock >= 0
                       AND ls.stock < p.min_stock THEN 'BAJO_MINIMO' END
           ], NULL) AS alertas
      FROM inv.products p
      LEFT JOIN inv.categories c ON c.tenant_id = p.tenant_id AND c.id = p.category_id
      LEFT JOIN cat_stats cs     ON cs.tenant_id = p.tenant_id AND cs.category_id = p.category_id
      LEFT JOIN latest_stock ls  ON ls.tenant_id = p.tenant_id AND ls.product_id = p.id
     WHERE p.is_active
)
SELECT f.*,
       CASE WHEN 'BAJO_MINIMO' = ANY (f.alertas) THEN greatest(f.stock_minimo - f.stock, 0) END AS sugerido_reponer,
       CASE WHEN f.alertas && ARRAY['COSTO_CERO_O_MINIMO','STOCK_NEGATIVO','COSTO_MUY_ALTO_VS_CATEGORIA'] THEN 'alta'
            WHEN f.alertas && ARRAY['BAJO_MINIMO','SIN_CATEGORIA','COSTO_MUY_BAJO_VS_CATEGORIA'] THEN 'media'
            ELSE 'baja' END AS severidad
  FROM flags f
 WHERE cardinality(f.alertas) > 0;

-- 5) DTE emitidos (FEL) vs venta POS por día
CREATE OR REPLACE VIEW analytics.v_fel_vs_pos_daily
WITH (security_invoker = true) AS
WITH fel AS (
    SELECT tenant_id, COALESCE(business_date, issue_date) AS fecha,
           sum(total) FILTER (WHERE status = 'vigente')                       AS fel_total_vigente,
           count(*)   FILTER (WHERE status = 'vigente')                       AS fel_documentos,
           count(*)   FILTER (WHERE status = 'anulado')                       AS fel_anulados,
           sum(total) FILTER (WHERE status = 'vigente' AND receiver_nit = 'CF') AS fel_consumidor_final,
           sum(total) FILTER (WHERE status = 'vigente' AND receiver_nit <> 'CF') AS fel_con_nit
      FROM fel.documents
     WHERE direction = 'issued' AND dte_type NOT IN ('NCRE','NABN')
     GROUP BY 1, 2
), ncre AS (
    SELECT tenant_id, COALESCE(business_date, issue_date) AS fecha, sum(total) AS notas_credito
      FROM fel.documents
     WHERE direction = 'issued' AND dte_type = 'NCRE' AND status = 'vigente'
     GROUP BY 1, 2
), pos AS (
    SELECT tenant_id, business_date AS fecha, sum(COALESCE(system_total, reported_total)) AS venta_pos,
           bool_or(closing_kind = 'combined') AS cierre_combinado
      FROM pos.shift_closings
     WHERE status NOT IN ('superseded','rejected')
     GROUP BY 1, 2
)
SELECT COALESCE(f.tenant_id, p.tenant_id) AS tenant_id,
       COALESCE(f.fecha, p.fecha)         AS fecha,
       analytics.dia_es(COALESCE(f.fecha, p.fecha)) AS dia,
       p.venta_pos,
       f.fel_total_vigente,
       n.notas_credito,
       f.fel_documentos, f.fel_anulados, f.fel_consumidor_final, f.fel_con_nit,
       (COALESCE(f.fel_total_vigente, 0) - COALESCE(n.notas_credito, 0) - COALESCE(p.venta_pos, 0)) AS diferencia,
       CASE WHEN p.venta_pos > 0 THEN round((COALESCE(f.fel_total_vigente,0) - COALESCE(n.notas_credito,0)) / p.venta_pos, 4) END AS pct_facturado,
       CASE WHEN p.venta_pos IS NULL THEN 'FALTA_VENTA_POS'
            WHEN f.fel_total_vigente IS NULL THEN 'FALTA_FEL'
            WHEN p.cierre_combinado THEN 'CIERRE_COMBINADO'
            WHEN abs(COALESCE(f.fel_total_vigente,0) - COALESCE(n.notas_credito,0) - p.venta_pos) <= 1 THEN 'CUADRA'
            ELSE 'DIFERENCIA' END AS estado
  FROM fel f
  FULL JOIN pos p ON p.tenant_id = f.tenant_id AND p.fecha = f.fecha
  LEFT JOIN ncre n ON n.tenant_id = COALESCE(f.tenant_id, p.tenant_id) AND n.fecha = COALESCE(f.fecha, p.fecha);

-- 6) Estado de resultados mensual (estructura de la hoja de resultados y
--    "Segmentación de Gastos app de finanzas"), más consumo de licor al costo del inventario.
CREATE OR REPLACE VIEW analytics.v_monthly_pnl_summary
WITH (security_invoker = true) AS
WITH tx AS (
    SELECT t.tenant_id, date_trunc('month', t.txn_date)::date AS mes, a.pl_group, a.account_class, t.amount_gtq
      FROM fin.transactions t
      JOIN fin.money_accounts ma ON ma.tenant_id = t.tenant_id AND ma.id = t.money_account_id
      LEFT JOIN fin.accounts a   ON a.tenant_id = t.tenant_id AND a.id = t.account_id
     WHERE t.status <> 'void'
       AND t.transfer_group_id IS NULL
       AND NOT ma.exclude_from_pnl
), agg AS (
    SELECT tenant_id, mes,
      sum(amount_gtq) FILTER (WHERE pl_group = 'ventas_tarjeta')      AS ingresos_tarjeta,
      sum(amount_gtq) FILTER (WHERE pl_group = 'ventas_efectivo')     AS ingresos_efectivo,
      sum(amount_gtq) FILTER (WHERE pl_group = 'ventas_eventos')      AS ingresos_eventos,
      sum(amount_gtq) FILTER (WHERE pl_group = 'otros_ingresos')      AS otros_ingresos,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'licores')            AS compras_licores,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'insumos')            AS insumos,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'cocina')             AS cocina,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'propinas')           AS propinas,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'sueldos')            AS sueldos,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'prestaciones')       AS prestaciones,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'gastos_fijos')       AS gastos_fijos,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'mantenimiento')      AS mantenimiento,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'fiscales')           AS fiscales,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'cortesias_casa')        AS cortesias_casa,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'marketing')          AS marketing,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'financieros')        AS financieros,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'cajas_chicas')       AS cajas_chicas,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'otros_gastos')       AS otros_gastos,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'inversiones')        AS inversiones,
      -sum(amount_gtq) FILTER (WHERE pl_group = 'utilidades')         AS utilidades_pagadas,
      sum(amount_gtq)  FILTER (WHERE pl_group IS NULL)                AS sin_clasificar_neto,
      sum(amount_gtq)  FILTER (WHERE account_class = 'income')        AS total_ingresos,
      -sum(amount_gtq) FILTER (WHERE account_class IN ('cogs','expense')
                                 AND COALESCE(pl_group,'') NOT IN ('inversiones','utilidades','no_operativo')) AS total_egresos_operativos
      FROM tx
     GROUP BY tenant_id, mes
), inv_m AS (
    SELECT tenant_id, date_trunc('month', business_date)::date AS mes,
           sum(cost_amount) FILTER (WHERE family = 'licores') AS licor_consumido_al_costo
      FROM inv.daily_consumption
     WHERE coverage_status <> 'missing'
     GROUP BY 1, 2
), budget AS (
    SELECT tenant_id, period_month AS mes, sum(amount) FILTER (WHERE kind = 'goal' AND pl_group = 'utilidad') AS meta_utilidad
      FROM fin.budgets GROUP BY 1, 2
)
SELECT a.*,
       COALESCE(a.total_ingresos, 0) - COALESCE(a.total_egresos_operativos, 0) AS utilidad_operativa,
       CASE WHEN a.total_ingresos > 0
            THEN round((COALESCE(a.total_ingresos,0) - COALESCE(a.total_egresos_operativos,0)) / a.total_ingresos, 4) END AS margen_operativo,
       i.licor_consumido_al_costo,
       CASE WHEN a.total_ingresos > 0 THEN round(i.licor_consumido_al_costo / a.total_ingresos, 4) END AS pct_licor_sobre_ingresos,
       b.meta_utilidad
  FROM agg a
  LEFT JOIN inv_m  i ON i.tenant_id = a.tenant_id AND i.mes = a.mes
  LEFT JOIN budget b ON b.tenant_id = a.tenant_id AND b.mes = a.mes;

-- 7) Salud de conectores (WhatsApp 401, sesión sistema de inventario vencida, login banco/SAT)
CREATE OR REPLACE VIEW analytics.v_connector_health
WITH (security_invoker = true) AS
SELECT c.tenant_id, c.id AS connector_id, c.provider, c.name, c.connector_type, c.status,
       c.needs_human_reason, c.last_success_at,
       round(extract(epoch FROM (now() - c.last_success_at)) / 3600.0, 1) AS horas_sin_exito,
       lr.status AS ultima_ejecucion, lr.started_at AS ultima_ejecucion_at, lr.error AS ultimo_error,
       CASE WHEN c.status = 'needs_human' THEN 'REQUIERE_PERSONA'
            WHEN c.status = 'error' OR lr.status = 'failed' THEN 'ERROR'
            WHEN c.last_success_at IS NULL OR c.last_success_at < now() - interval '36 hours' THEN 'ATRASADO'
            ELSE 'OK' END AS semaforo
  FROM platform.connectors c
  LEFT JOIN LATERAL (
        SELECT r.status, r.started_at, r.error FROM platform.connector_sync_runs r
         WHERE r.tenant_id = c.tenant_id AND r.connector_id = c.id
         ORDER BY r.started_at DESC LIMIT 1) lr ON true
 WHERE c.status <> 'disabled';

-- 8) Cuentas por cobrar y por pagar abiertas (reemplaza "CUENTAS PENDIENTES")
CREATE OR REPLACE VIEW analytics.v_open_receivables_payables
WITH (security_invoker = true) AS
SELECT tenant_id, 'CxC'::text AS tipo, category AS categoria, counterparty_name AS contraparte,
       description AS descripcion, start_date AS fecha, due_date AS vence, original_amount AS monto_inicial,
       balance AS saldo, status AS estado, responsible AS responsable, pending_action AS accion_pendiente,
       CASE WHEN due_date < CURRENT_DATE THEN CURRENT_DATE - due_date END AS dias_vencido, id
  FROM fin.receivables
 WHERE status NOT IN ('paid','written_off') AND balance > 0
UNION ALL
SELECT b.tenant_id, 'CxP', 'proveedores', s.name, COALESCE(b.bill_number, 'Factura'), b.issue_date, b.due_date,
       b.total, b.balance, b.status, NULL, NULL,
       CASE WHEN b.due_date < CURRENT_DATE THEN CURRENT_DATE - b.due_date END, b.id
  FROM fin.bills b
  JOIN core.suppliers s ON s.tenant_id = b.tenant_id AND s.id = b.supplier_id
 WHERE b.status IN ('open','partial','disputed') AND b.balance > 0;

-- =============================================================================
-- PERMISOS
-- =============================================================================
GRANT USAGE ON SCHEMA platform, core, hr, fin, bank, pos, fel, inv, acct, crm, analytics TO erp_api, erp_bi_reader, erp_admin;

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA core, hr, fin, bank, pos, fel, inv, acct, crm TO erp_api;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA platform TO erp_api;
REVOKE INSERT, UPDATE, DELETE ON platform.audit_log, platform.process_catalog,
                                 platform.process_releases, platform.tenants FROM erp_api;
REVOKE DELETE ON platform.raw_ingestions, platform.approval_requests, platform.agent_runs,
                 platform.connector_sync_runs FROM erp_api;
GRANT SELECT ON ALL TABLES IN SCHEMA analytics TO erp_api;

-- El BI necesita SELECT sobre tablas base porque las vistas son security_invoker;
-- igual queda limitado por RLS (tenant + módulos).
GRANT SELECT ON ALL TABLES IN SCHEMA core, hr, fin, bank, pos, fel, inv, acct, crm, analytics TO erp_bi_reader;
GRANT SELECT ON platform.tenants, platform.branches, platform.connectors,
                platform.connector_sync_runs, platform.data_quality_issues TO erp_bi_reader;

GRANT ALL ON ALL TABLES IN SCHEMA platform, core, hr, fin, bank, pos, fel, inv, acct, crm, analytics TO erp_admin;
REVOKE UPDATE, DELETE, TRUNCATE ON platform.audit_log FROM erp_admin, erp_api, erp_bi_reader;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA platform, inv, analytics TO erp_api, erp_bi_reader, erp_admin;
-- Funciones contables que escriben (pólizas, cierres, depreciación) solo para API y admin;
-- el BI únicamente lee las vistas.
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA acct TO erp_api, erp_admin;
-- CRM: las funciones que mueven dinero o crean pólizas solo para API y admin.
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA crm TO erp_api, erp_admin;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA crm FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA acct FROM PUBLIC;
GRANT EXECUTE ON FUNCTION acct.statutory_rate(text, date), acct.gt_default_rate(text) TO erp_bi_reader;

COMMENT ON SCHEMA platform  IS 'Capa multi-tenant: negocios, conectores, ingesta cruda, procesos versionados, agentes, aprobaciones y auditoría';
COMMENT ON SCHEMA core      IS 'Datos maestros compartidos: unidades de negocio, proveedores, clientes, métodos de pago';
COMMENT ON SCHEMA hr        IS 'Empleados, horarios, asistencia y planilla';
COMMENT ON SCHEMA fin       IS 'Catálogo de cuentas, cajas, libro de transacciones, CxP, CxC, presupuestos, utilidades, conciliaciones';
COMMENT ON SCHEMA bank      IS 'Cuentas y movimientos bancarios, liquidaciones de tarjeta (LIQ POS), saldos';
COMMENT ON SCHEMA pos       IS 'Días operativos, cierres de turno, ventas, propinas, eventos, depósitos';
COMMENT ON SCHEMA fel       IS 'Documentos tributarios electrónicos (SAT) emitidos y recibidos';
COMMENT ON SCHEMA inv       IS 'Inventario: productos, recetas, compras, kardex, conteos y consumo por día de negocio';
COMMENT ON SCHEMA acct      IS 'Contabilidad formal Guatemala: partida doble, periodos, reglas de contabilización, activos fijos, SAT y prestaciones';
COMMENT ON SCHEMA crm       IS 'CRM comercial genérico: prospectos, embudo, cotizaciones versionadas, contratos, cobros y anticipos, ejecución de eventos/proyectos, personal, viáticos y costos';
COMMENT ON SCHEMA analytics IS 'Vistas de solo lectura para agentes y dashboard (security_invoker)';

-- [Supabase] extensions.digest() (pgcrypto) vive en el esquema 'extensions'
GRANT USAGE ON SCHEMA extensions TO erp_api, erp_bi_reader, erp_admin;
