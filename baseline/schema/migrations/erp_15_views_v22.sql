-- =============================================================================
-- ANALYTICS (v2.2) – socios y distribución, estado de resultados completo,
-- flujo de caja e índices financieros. Todas con security_invoker.
-- Montos en GTQ. Los porcentajes (_pct) van en escala 0-100 con 2 decimales.
-- =============================================================================

-- 19) Estado de resultados completo, en dos bases con las mismas columnas:
--     GERENCIAL  = flujo de fin.transactions (respeta exclude_from_pnl y transfer_group_id; no incluye depreciación)
--     CONTABLE   = pólizas contabilizadas de acct.journal_lines (sin pólizas de cierre; incluye depreciación)
--     Rubros: ingresos (rubros ventas_* y otros), costo de ventas (cuentas cogs o rubros licores/insumos/cocina),
--     gastos operativos (resto de gastos), depreciación (pólizas de depreciación), financieros (rubro financieros),
--     impuestos (rubro fiscales). Los rubros inversiones, utilidades y no_operativo quedan fuera del resultado.
CREATE OR REPLACE VIEW analytics.v_income_statement_full
WITH (security_invoker = true) AS
WITH raw AS (
    SELECT 'GERENCIAL'::text AS base, t.tenant_id, date_trunc('month', t.txn_date)::date AS mes,
           a.account_class, a.pl_group, a.is_deductible, t.amount_gtq AS signed, false AS is_dep
      FROM fin.transactions t
      JOIN fin.money_accounts ma ON ma.tenant_id = t.tenant_id AND ma.id = t.money_account_id
      LEFT JOIN fin.accounts a   ON a.tenant_id = t.tenant_id AND a.id = t.account_id
     WHERE t.status <> 'void' AND t.transfer_group_id IS NULL AND NOT ma.exclude_from_pnl
       -- los movimientos de capital y de préstamos de socios no son resultado aunque no tengan rubro
       AND NOT EXISTS (SELECT 1 FROM fin.partner_loan_movements pm WHERE pm.tenant_id = t.tenant_id AND pm.fin_transaction_id = t.id)
       AND NOT EXISTS (SELECT 1 FROM fin.partner_capital_movements pc WHERE pc.tenant_id = t.tenant_id AND pc.fin_transaction_id = t.id)
    UNION ALL
    SELECT 'CONTABLE', l.tenant_id, date_trunc('month', e.entry_date)::date,
           a.account_class, a.pl_group, a.is_deductible, l.credit_gtq - l.debit_gtq, (e.entry_type = 'depreciacion')
      FROM acct.journal_lines l
      JOIN acct.journal_entries e ON e.tenant_id = l.tenant_id AND e.id = l.journal_entry_id
      JOIN fin.accounts a         ON a.tenant_id = l.tenant_id AND a.id = l.account_id
     WHERE e.status IN ('posted','reversed') AND e.entry_type <> 'cierre'
), cls AS (
    SELECT base, tenant_id, mes, signed, pl_group, is_deductible,
           CASE WHEN account_class IS NULL THEN 'sin_clasificar'
                WHEN account_class NOT IN ('income','cogs','expense') THEN 'fuera'
                WHEN COALESCE(pl_group, '') IN ('inversiones','utilidades','no_operativo') THEN 'fuera'
                WHEN account_class = 'income' AND pl_group = 'financieros' THEN 'ingreso_financiero'
                WHEN account_class = 'income' THEN 'ingreso'
                WHEN pl_group = 'financieros' THEN 'gasto_financiero'
                WHEN pl_group = 'fiscales' THEN 'impuesto'
                WHEN is_dep THEN 'depreciacion'
                WHEN account_class = 'cogs' OR pl_group IN ('licores','insumos','cocina') THEN 'costo'
                ELSE 'gasto_operativo' END AS rubro
      FROM raw
), agg AS (
    SELECT base, tenant_id, mes,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'ingreso' AND pl_group = 'ventas_tarjeta'), 0)  AS ingresos_tarjeta,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'ingreso' AND pl_group = 'ventas_efectivo'), 0) AS ingresos_efectivo,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'ingreso' AND pl_group = 'ventas_eventos'), 0)  AS ingresos_eventos,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'ingreso' AND COALESCE(pl_group, '') NOT IN ('ventas_tarjeta','ventas_efectivo','ventas_eventos')), 0) AS otros_ingresos,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'ingreso'), 0)                                  AS ingresos_totales,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'costo'), 0)                                   AS costo_ventas,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'costo' AND pl_group = 'licores'), 0)          AS compras_licores,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'gasto_operativo'), 0)                         AS gastos_operativos,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'gasto_operativo' AND pl_group IN ('sueldos','prestaciones')), 0) AS mano_de_obra,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'depreciacion'), 0)                            AS depreciacion_amortizacion,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'ingreso_financiero'), 0)                       AS ingresos_financieros,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'gasto_financiero'), 0)                        AS gastos_financieros,
           COALESCE(-sum(signed) FILTER (WHERE rubro = 'impuesto'), 0)                                AS impuestos,
           COALESCE(-sum(signed) FILTER (WHERE rubro IN ('costo','gasto_operativo','depreciacion','gasto_financiero') AND is_deductible), 0)     AS gastos_deducibles,
           COALESCE(-sum(signed) FILTER (WHERE rubro IN ('costo','gasto_operativo','depreciacion','gasto_financiero') AND NOT is_deductible), 0) AS gastos_no_deducibles,
           COALESCE(sum(signed) FILTER (WHERE rubro = 'sin_clasificar'), 0)                           AS sin_clasificar_neto
      FROM cls WHERE rubro <> 'fuera'
     GROUP BY base, tenant_id, mes
), calc AS (
    SELECT a.*, a.ingresos_totales - a.costo_ventas AS utilidad_bruta,
           a.ingresos_totales - a.costo_ventas - a.gastos_operativos AS ebitda
      FROM agg a
)
SELECT c.tenant_id, c.base, c.mes,
       c.ingresos_tarjeta, c.ingresos_efectivo, c.ingresos_eventos, c.otros_ingresos, c.ingresos_totales,
       c.costo_ventas, c.utilidad_bruta,
       CASE WHEN c.ingresos_totales <> 0 THEN round(100 * c.utilidad_bruta / c.ingresos_totales, 2) END AS margen_bruto_pct,
       c.gastos_operativos, c.ebitda,
       CASE WHEN c.ingresos_totales <> 0 THEN round(100 * c.ebitda / c.ingresos_totales, 2) END AS margen_ebitda_pct,
       c.depreciacion_amortizacion,
       c.ebitda - c.depreciacion_amortizacion AS utilidad_operativa_ebit,
       CASE WHEN c.ingresos_totales <> 0 THEN round(100 * (c.ebitda - c.depreciacion_amortizacion) / c.ingresos_totales, 2) END AS margen_operativo_pct,
       c.ingresos_financieros, c.gastos_financieros,
       c.ebitda - c.depreciacion_amortizacion + c.ingresos_financieros - c.gastos_financieros AS utilidad_antes_impuestos,
       c.impuestos,
       c.ebitda - c.depreciacion_amortizacion + c.ingresos_financieros - c.gastos_financieros - c.impuestos AS utilidad_neta,
       CASE WHEN c.ingresos_totales <> 0
            THEN round(100 * (c.ebitda - c.depreciacion_amortizacion + c.ingresos_financieros - c.gastos_financieros - c.impuestos) / c.ingresos_totales, 2) END AS margen_neto_pct,
       c.gastos_deducibles, c.gastos_no_deducibles,
       c.mano_de_obra, c.compras_licores, c.sin_clasificar_neto
  FROM calc c;

-- 20) Estado de flujo de caja mensual (método directo) sobre las cuentas líquidas.
--     Excluye los traslados entre cuentas propias; saldo_final = saldo_inicial + flujo_neto siempre.
--     Operativo: cobros y pagos del giro (incluye intereses y capital de trabajo).
--     Inversión: activos fijos y otros activos no corrientes, rubro inversiones, traslados a cuentas de inversión.
--     Financiamiento: aportes y retiros de capital, préstamos de socios, deuda financiera, pago de utilidades.
--     opening_balance de las cajas se toma como GTQ (los saldos en USD se cargan como transacción de apertura).
CREATE OR REPLACE VIEW analytics.v_cash_flow_statement
WITH (security_invoker = true) AS
WITH cash_acc AS (
    SELECT tenant_id, id, opening_balance FROM fin.money_accounts
     WHERE kind IN ('bank','cash_sales','cash_expenses','petty_cash','change_fund','cash_usd')
), tx AS (
    SELECT t.tenant_id, date_trunc('month', t.txn_date)::date AS mes, t.amount_gtq AS amt,
           a.account_class, a.pl_group, a.bs_group,
           (t.transfer_group_id IS NOT NULL AND x.kind IS NULL)                      AS is_internal,
           x.kind                                                                  AS ext_kind,
           CASE WHEN EXISTS (SELECT 1 FROM fin.partner_capital_movements m WHERE m.tenant_id = t.tenant_id AND m.fin_transaction_id = t.id) THEN 'capital'
                WHEN EXISTS (SELECT 1 FROM fin.partner_loan_movements m    WHERE m.tenant_id = t.tenant_id AND m.fin_transaction_id = t.id) THEN 'prestamo_socio'
                WHEN EXISTS (SELECT 1 FROM fin.distribution_lines d        WHERE d.tenant_id = t.tenant_id AND d.fin_transaction_id = t.id) THEN 'dividendos'
           END AS link_kind
      FROM fin.transactions t
      JOIN cash_acc ca ON ca.tenant_id = t.tenant_id AND ca.id = t.money_account_id
      LEFT JOIN fin.accounts a ON a.tenant_id = t.tenant_id AND a.id = t.account_id
      LEFT JOIN LATERAL (
            SELECT oma.kind FROM fin.transactions o
              JOIN fin.money_accounts oma ON oma.tenant_id = o.tenant_id AND oma.id = o.money_account_id
             WHERE o.tenant_id = t.tenant_id AND o.transfer_group_id = t.transfer_group_id AND o.id <> t.id AND o.status <> 'void'
               AND oma.kind NOT IN ('bank','cash_sales','cash_expenses','petty_cash','change_fund','cash_usd')
             LIMIT 1) x ON t.transfer_group_id IS NOT NULL
     WHERE t.status <> 'void'
), cls AS (
    SELECT tenant_id, mes, amt,
           CASE WHEN is_internal THEN 'interno'
                WHEN link_kind IS NOT NULL THEN 'financiamiento'
                WHEN ext_kind IS NOT NULL THEN CASE WHEN ext_kind = 'investment' THEN 'inversion' ELSE 'financiamiento' END
                WHEN account_class = 'equity' OR pl_group = 'utilidades'
                     OR bs_group IN ('financial_debt_current','non_current_liability') THEN 'financiamiento'
                WHEN pl_group = 'inversiones' OR bs_group IN ('fixed_asset','other_non_current_asset')
                     OR (account_class = 'asset' AND bs_group IS NULL) THEN 'inversion'
                ELSE 'operativo' END AS actividad,
           CASE WHEN link_kind IS NOT NULL THEN link_kind
                WHEN pl_group = 'utilidades' THEN 'dividendos'
                WHEN account_class = 'equity' THEN 'capital' END AS fin_tipo
      FROM tx
), m AS (
    SELECT tenant_id, mes,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'operativo' AND amt > 0), 0)  AS cobros_operativos,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'operativo' AND amt < 0), 0)  AS pagos_operativos,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'operativo'), 0)              AS flujo_operativo,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'inversion'), 0)              AS flujo_inversion,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'financiamiento' AND fin_tipo = 'capital'), 0)        AS aportes_retiros_capital,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'financiamiento' AND fin_tipo = 'prestamo_socio'), 0) AS prestamos_socios_neto,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'financiamiento' AND fin_tipo = 'dividendos'), 0)     AS pago_utilidades_dividendos,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'financiamiento' AND fin_tipo IS NULL), 0)            AS otros_financiamiento,
           COALESCE(sum(amt) FILTER (WHERE actividad = 'financiamiento'), 0)         AS flujo_financiamiento,
           COALESCE(sum(amt) FILTER (WHERE actividad <> 'interno'), 0)               AS flujo_neto,
           COALESCE(sum(amt), 0)                                                     AS movimiento_total
      FROM cls GROUP BY tenant_id, mes
), opening AS (
    SELECT tenant_id, sum(opening_balance) AS saldo_apertura FROM cash_acc GROUP BY tenant_id
)
SELECT m.tenant_id, m.mes,
       COALESCE(o.saldo_apertura, 0) + COALESCE(sum(m.movimiento_total) OVER w - m.movimiento_total, 0) AS saldo_inicial,
       m.cobros_operativos, m.pagos_operativos, m.flujo_operativo,
       m.flujo_inversion,
       m.aportes_retiros_capital, m.prestamos_socios_neto, m.pago_utilidades_dividendos, m.otros_financiamiento, m.flujo_financiamiento,
       m.flujo_neto,
       COALESCE(o.saldo_apertura, 0) + sum(m.movimiento_total) OVER w AS saldo_final
  FROM m
  LEFT JOIN opening o ON o.tenant_id = m.tenant_id
WINDOW w AS (PARTITION BY m.tenant_id ORDER BY m.mes ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW);

-- 21) Índices financieros mensuales para restaurante/bar y empresa.
--     Resultados: base CONTABLE cuando el mes tiene pólizas con ingresos; si no, GERENCIAL (columna base_resultados).
--     Balance: cuentas con fin.accounts.bs_group (corriente/no corriente). Si faltan, el índice queda en NULL.
--     Costo primo = (costo de ventas + sueldos y prestaciones) / ingresos. % licor = consumo de licor al costo del
--     inventario (inv.daily_consumption) o, si no hay, compras de licores. Días de CxP sobre el costo de ventas.
CREATE OR REPLACE VIEW analytics.v_financial_ratios
WITH (security_invoker = true) AS
WITH chosen AS (
    SELECT DISTINCT ON (tenant_id, mes) *
      FROM analytics.v_income_statement_full
     ORDER BY tenant_id, mes,
              CASE WHEN base = 'CONTABLE' AND ingresos_totales <> 0 THEN 0 WHEN base = 'GERENCIAL' THEN 1 ELSE 2 END
), bal AS (
    SELECT p.tenant_id, date_trunc('month', p.start_date)::date AS mes, a.account_class, a.bs_group, sum(l.debit_gtq - l.credit_gtq) AS net
      FROM acct.fiscal_periods p
      JOIN acct.journal_entries e ON e.tenant_id = p.tenant_id AND e.status IN ('posted','reversed')
      JOIN acct.fiscal_periods mp ON mp.tenant_id = e.tenant_id AND mp.id = e.fiscal_period_id AND mp.start_date <= p.start_date
      JOIN acct.journal_lines l   ON l.tenant_id = e.tenant_id AND l.journal_entry_id = e.id
      JOIN fin.accounts a         ON a.tenant_id = l.tenant_id AND a.id = l.account_id
     WHERE a.account_class IN ('asset','transfer','liability')
     GROUP BY 1, 2, 3, 4
), bsum AS (
    SELECT tenant_id, mes,
           sum(net) FILTER (WHERE bs_group IN ('cash','receivables','inventory','other_current_asset'))        AS activo_corriente,
           sum(net) FILTER (WHERE bs_group = 'inventory')                                                      AS inventarios,
           sum(net) FILTER (WHERE bs_group = 'receivables')                                                    AS cuentas_por_cobrar,
           sum(net) FILTER (WHERE account_class IN ('asset','transfer'))                                       AS activo_total,
           -sum(net) FILTER (WHERE bs_group IN ('accounts_payable','other_current_liability','financial_debt_current')) AS pasivo_corriente,
           -sum(net) FILTER (WHERE bs_group = 'accounts_payable')                                              AS cuentas_por_pagar,
           -sum(net) FILTER (WHERE account_class = 'liability')                                                AS pasivo_total
      FROM bal GROUP BY tenant_id, mes
), licor AS (
    SELECT tenant_id, date_trunc('month', business_date)::date AS mes, sum(cost_amount) AS licor_consumido
      FROM inv.daily_consumption WHERE family = 'licores' AND coverage_status <> 'missing' GROUP BY 1, 2
)
SELECT c.tenant_id, c.mes, c.base AS base_resultados,
       c.ingresos_totales,
       CASE WHEN c.ingresos_totales <> 0 THEN c.margen_bruto_pct END                                   AS margen_bruto_pct,
       c.margen_operativo_pct, c.margen_neto_pct, c.margen_ebitda_pct                                  AS ebitda_pct,
       CASE WHEN c.ingresos_totales > 0 THEN round(100 * (c.costo_ventas + c.mano_de_obra) / c.ingresos_totales, 2) END AS costo_primo_pct,
       CASE WHEN c.ingresos_totales > 0 THEN round(100 * COALESCE(l.licor_consumido, c.compras_licores) / c.ingresos_totales, 2) END AS pct_licor_sobre_ingresos,
       CASE WHEN l.licor_consumido IS NOT NULL THEN 'CONSUMO' ELSE 'COMPRAS' END                        AS licor_base,
       CASE WHEN c.ingresos_totales > 0 THEN round(100 * c.mano_de_obra / c.ingresos_totales, 2) END   AS pct_mano_de_obra_sobre_ingresos,
       CASE WHEN b.pasivo_corriente > 0 THEN round(b.activo_corriente / b.pasivo_corriente, 2) END     AS liquidez_corriente,
       CASE WHEN b.pasivo_corriente > 0 THEN round((b.activo_corriente - COALESCE(b.inventarios, 0)) / b.pasivo_corriente, 2) END AS prueba_acida,
       CASE WHEN b.activo_total > 0 THEN round(b.pasivo_total / b.activo_total, 4) END                  AS endeudamiento,
       CASE WHEN c.costo_ventas > 0 AND b.inventarios IS NOT NULL
            THEN round(b.inventarios / c.costo_ventas * dm.dias, 1) END                                 AS dias_inventario,
       CASE WHEN c.ingresos_totales > 0 AND b.cuentas_por_cobrar IS NOT NULL
            THEN round(b.cuentas_por_cobrar / c.ingresos_totales * dm.dias, 1) END                      AS dias_cxc,
       CASE WHEN c.costo_ventas > 0 AND b.cuentas_por_pagar IS NOT NULL
            THEN round(b.cuentas_por_pagar / c.costo_ventas * dm.dias, 1) END                           AS dias_cxp,
       b.activo_corriente, b.pasivo_corriente, b.activo_total, b.pasivo_total, b.inventarios, b.cuentas_por_cobrar, b.cuentas_por_pagar
  FROM chosen c
  LEFT JOIN bsum b  ON b.tenant_id = c.tenant_id AND b.mes = c.mes
  LEFT JOIN licor l ON l.tenant_id = c.tenant_id AND l.mes = c.mes
  CROSS JOIN LATERAL (SELECT extract(day FROM (c.mes + interval '1 month - 1 day'))::numeric AS dias) dm;

-- 22) Socios: capital, participación vigente, utilidades, dividendos, ISR y cuenta corriente
CREATE OR REPLACE VIEW analytics.v_partner_equity_and_distributions
WITH (security_invoker = true) AS
WITH cap AS (
    SELECT tenant_id, partner_id,
           COALESCE(sum(amount_gtq) FILTER (WHERE movement_type = 'aportacion_efectivo'), 0)    AS aportes_efectivo,
           COALESCE(sum(amount_gtq) FILTER (WHERE movement_type = 'aportacion_especie'), 0)     AS aportes_especie,
           COALESCE(sum(amount_gtq) FILTER (WHERE movement_type = 'reinversion_utilidades'), 0) AS utilidades_reinvertidas,
           COALESCE(sum(amount_gtq) FILTER (WHERE movement_type = 'retiro_capital'), 0)         AS retiros_capital
      FROM fin.partner_capital_movements WHERE status = 'applied' GROUP BY 1, 2
), dist AS (
    SELECT l.tenant_id, l.partner_id,
           COALESCE(sum(l.gross_amount) FILTER (WHERE r.status IN ('approved','partial','paid')), 0)                       AS utilidades_asignadas,
           COALESCE(sum(l.gross_amount) FILTER (WHERE r.status = 'draft'), 0)                                              AS dividendos_en_borrador,
           COALESCE(sum(l.gross_amount) FILTER (WHERE l.status = 'paid'), 0)                                               AS dividendos_brutos_pagados,
           COALESCE(sum(l.net_amount) FILTER (WHERE l.status = 'paid'), 0)                                                 AS dividendos_netos_pagados,
           COALESCE(sum(l.net_amount) FILTER (WHERE l.status = 'pending' AND r.status IN ('approved','partial')), 0)       AS dividendos_pendientes_por_pagar,
           COALESCE(sum(l.isr_withheld_amount) FILTER (WHERE l.status = 'paid'), 0)                                        AS isr_retenido,
           COALESCE(sum(l.isr_withheld_amount) FILTER (WHERE l.status = 'pending' AND r.status IN ('approved','partial')), 0) AS isr_por_retener
      FROM fin.distribution_lines l
      JOIN fin.distribution_runs r ON r.tenant_id = l.tenant_id AND r.id = l.run_id
     WHERE l.status <> 'void' AND r.status <> 'void'
     GROUP BY 1, 2
), ln AS (
    SELECT tenant_id, partner_id,
           COALESCE(sum(principal_balance + interest_balance) FILTER (WHERE loan_kind IN ('partner_to_company','expense_reimbursement')), 0) AS saldo_a_favor_del_socio,
           COALESCE(sum(principal_balance + interest_balance) FILTER (WHERE loan_kind = 'company_to_partner'), 0)                            AS saldo_por_cobrar_al_socio
      FROM fin.partner_loans WHERE status IN ('active','settled') GROUP BY 1, 2
), base AS (
    SELECT p.tenant_id, p.id AS partner_id, p.full_name AS socio, p.role AS cargo, p.partner_type AS tipo_socio, p.tax_id AS nit,
           p.shares_held AS acciones_o_cuotas, fin.partner_share_at(p.id, CURRENT_DATE) AS participacion_vigente_pct
      FROM fin.partners p
)
SELECT b.tenant_id, b.partner_id, b.socio, b.cargo, b.tipo_socio, b.nit, b.acciones_o_cuotas,
       b.participacion_vigente_pct,
       sum(b.participacion_vigente_pct) OVER (PARTITION BY b.tenant_id) AS participacion_total_pct,
       abs(sum(b.participacion_vigente_pct) OVER (PARTITION BY b.tenant_id) - 100) < 0.0001 AS participacion_cuadra,
       COALESCE(c.aportes_efectivo, 0) AS aportes_efectivo, COALESCE(c.aportes_especie, 0) AS aportes_especie,
       COALESCE(c.utilidades_reinvertidas, 0) AS utilidades_reinvertidas, COALESCE(c.retiros_capital, 0) AS retiros_capital,
       COALESCE(c.aportes_efectivo, 0) + COALESCE(c.aportes_especie, 0) + COALESCE(c.utilidades_reinvertidas, 0) - COALESCE(c.retiros_capital, 0) AS capital_aportado_neto,
       COALESCE(d.utilidades_asignadas, 0) AS utilidades_asignadas, COALESCE(d.dividendos_en_borrador, 0) AS dividendos_en_borrador,
       COALESCE(d.dividendos_brutos_pagados, 0) AS dividendos_brutos_pagados, COALESCE(d.dividendos_netos_pagados, 0) AS dividendos_netos_pagados,
       COALESCE(d.dividendos_pendientes_por_pagar, 0) AS dividendos_pendientes_por_pagar,
       COALESCE(d.isr_retenido, 0) AS isr_retenido, COALESCE(d.isr_por_retener, 0) AS isr_por_retener,
       COALESCE(n.saldo_a_favor_del_socio, 0) AS saldo_a_favor_del_socio, COALESCE(n.saldo_por_cobrar_al_socio, 0) AS saldo_por_cobrar_al_socio,
       COALESCE(n.saldo_a_favor_del_socio, 0) - COALESCE(n.saldo_por_cobrar_al_socio, 0) AS saldo_cuenta_corriente   -- positivo: la sociedad le debe al socio
  FROM base b
  LEFT JOIN cap c  ON c.tenant_id = b.tenant_id AND c.partner_id = b.partner_id
  LEFT JOIN dist d ON d.tenant_id = b.tenant_id AND d.partner_id = b.partner_id
  LEFT JOIN ln n   ON n.tenant_id = b.tenant_id AND n.partner_id = b.partner_id;
