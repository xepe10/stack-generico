-- =============================================================================
-- ANALYTICS (v2.0) – vistas contables y libros legales SAT
-- Todas con security_invoker: requieren módulo 'acct' (y 'fin'/'fel'/'hr' según
-- la vista) en el contexto de la sesión. Montos en GTQ.
-- Se incluyen pólizas 'posted' y 'reversed': la reversión es otra póliza
-- contabilizada que anula el efecto, como exige un libro legal.
-- =============================================================================

-- 9) Balance de Comprobación por periodo (saldo inicial, Debe, Haber, saldo final)
CREATE OR REPLACE VIEW analytics.v_trial_balance
WITH (security_invoker = true) AS
WITH mov AS (
    SELECT l.tenant_id, e.fiscal_period_id, l.account_id,
           sum(l.debit_gtq) AS d, sum(l.credit_gtq) AS c
      FROM acct.journal_lines l
      JOIN acct.journal_entries e ON e.tenant_id = l.tenant_id AND e.id = l.journal_entry_id
     WHERE e.status IN ('posted','reversed')
     GROUP BY 1, 2, 3
), grid AS (
    SELECT p.tenant_id, p.id AS period_id, p.fiscal_year_id, p.period_no, p.start_date, p.end_date, m.account_id,
           sum(m.d) FILTER (WHERE mp.start_date < p.start_date
                              AND (a.account_class IN ('asset','liability','equity','transfer') OR mp.start_date >= fy.start_date)) AS open_d,
           sum(m.c) FILTER (WHERE mp.start_date < p.start_date
                              AND (a.account_class IN ('asset','liability','equity','transfer') OR mp.start_date >= fy.start_date)) AS open_c,
           sum(m.d) FILTER (WHERE m.fiscal_period_id = p.id) AS per_d,
           sum(m.c) FILTER (WHERE m.fiscal_period_id = p.id) AS per_c
      FROM acct.fiscal_periods p
      JOIN acct.fiscal_years fy  ON fy.tenant_id = p.tenant_id AND fy.id = p.fiscal_year_id
      JOIN mov m                 ON m.tenant_id = p.tenant_id
      JOIN acct.fiscal_periods mp ON mp.tenant_id = m.tenant_id AND mp.id = m.fiscal_period_id AND mp.start_date <= p.start_date
      JOIN fin.accounts a        ON a.tenant_id = m.tenant_id AND a.id = m.account_id
     GROUP BY 1, 2, 3, 4, 5, 6, 7
), calc AS (
    SELECT g.*, a.code, a.name, a.account_class, a.normal_balance,
           COALESCE(g.open_d,0) - COALESCE(g.open_c,0) AS open_net,
           COALESCE(g.open_d,0) - COALESCE(g.open_c,0) + COALESCE(g.per_d,0) - COALESCE(g.per_c,0) AS close_net
      FROM grid g
      JOIN fin.accounts a ON a.tenant_id = g.tenant_id AND a.id = g.account_id
)
SELECT c.tenant_id, c.period_id, fy.year_code AS ejercicio, c.period_no AS periodo, c.start_date AS desde, c.end_date AS hasta,
       c.account_id, c.code AS codigo, c.name AS cuenta, c.account_class AS clase, c.normal_balance AS naturaleza,
       CASE WHEN c.normal_balance = 'debit' THEN c.open_net ELSE -c.open_net END   AS saldo_inicial,
       COALESCE(c.per_d, 0)                                                        AS debe,
       COALESCE(c.per_c, 0)                                                        AS haber,
       CASE WHEN c.normal_balance = 'debit' THEN c.close_net ELSE -c.close_net END AS saldo_final,
       GREATEST(c.close_net, 0)                                                    AS saldo_deudor,
       GREATEST(-c.close_net, 0)                                                   AS saldo_acreedor
  FROM calc c
  JOIN acct.fiscal_years fy ON fy.tenant_id = c.tenant_id AND fy.id = c.fiscal_year_id
 WHERE c.open_net <> 0 OR COALESCE(c.per_d,0) <> 0 OR COALESCE(c.per_c,0) <> 0;

-- 10) Balance General al cierre de cada periodo (Activo = Pasivo + Patrimonio).
--     Los resultados aún no cerrados contra utilidades acumuladas se muestran en
--     Patrimonio como "Resultado del ejercicio" y "Resultados de ejercicios anteriores".
CREATE OR REPLACE VIEW analytics.v_balance_sheet
WITH (security_invoker = true) AS
WITH cum AS (
    SELECT p.tenant_id, p.id AS period_id, p.end_date, fy.start_date AS fy_start, l.account_id,
           sum(l.debit_gtq - l.credit_gtq) AS net_all,
           sum(l.debit_gtq - l.credit_gtq) FILTER (WHERE mp.start_date >= fy.start_date) AS net_fy
      FROM acct.fiscal_periods p
      JOIN acct.fiscal_years fy   ON fy.tenant_id = p.tenant_id AND fy.id = p.fiscal_year_id
      JOIN acct.journal_entries e ON e.tenant_id = p.tenant_id AND e.status IN ('posted','reversed')
      JOIN acct.fiscal_periods mp ON mp.tenant_id = e.tenant_id AND mp.id = e.fiscal_period_id AND mp.start_date <= p.start_date
      JOIN acct.journal_lines l   ON l.tenant_id = e.tenant_id AND l.journal_entry_id = e.id
     GROUP BY 1, 2, 3, 4, 5
), detail AS (
    SELECT c.tenant_id, c.period_id, c.end_date,
           CASE WHEN a.account_class IN ('asset','transfer') THEN 'ACTIVO'
                WHEN a.account_class = 'liability' THEN 'PASIVO' ELSE 'PATRIMONIO' END AS seccion,
           CASE WHEN a.account_class IN ('asset','transfer') THEN 1 WHEN a.account_class = 'liability' THEN 2 ELSE 3 END AS orden,
           a.code AS codigo, a.name AS cuenta,
           CASE WHEN a.account_class IN ('asset','transfer') THEN c.net_all ELSE -c.net_all END AS saldo
      FROM cum c JOIN fin.accounts a ON a.tenant_id = c.tenant_id AND a.id = c.account_id
     WHERE a.account_class IN ('asset','transfer','liability','equity')
), results AS (
    SELECT c.tenant_id, c.period_id, c.end_date,
           -sum(COALESCE(c.net_fy, 0))                 AS resultado_ejercicio,
           -sum(c.net_all - COALESCE(c.net_fy, 0))     AS resultado_anterior
      FROM cum c JOIN fin.accounts a ON a.tenant_id = c.tenant_id AND a.id = c.account_id
     WHERE a.account_class IN ('income','cogs','expense','other')
     GROUP BY 1, 2, 3
)
SELECT tenant_id, period_id, end_date AS fecha_corte, seccion, orden, codigo, cuenta, saldo
  FROM detail WHERE saldo <> 0
UNION ALL
SELECT tenant_id, period_id, end_date, 'PATRIMONIO', 3, '3.RES.EJ', 'Resultado del ejercicio (no cerrado)', resultado_ejercicio
  FROM results WHERE resultado_ejercicio <> 0
UNION ALL
SELECT tenant_id, period_id, end_date, 'PATRIMONIO', 3, '3.RES.ANT', 'Resultados de ejercicios anteriores (no cerrados)', resultado_anterior
  FROM results WHERE resultado_anterior <> 0;

-- 11) Libro de Ventas SAT (DTE emitidos). NCRE resta; anuladas se listan en cero.
CREATE OR REPLACE VIEW analytics.v_sat_libro_ventas
WITH (security_invoker = true) AS
WITH lines AS (
    SELECT tenant_id, document_id,
           sum(taxable_amount) FILTER (WHERE good_or_service = 'B') AS base_b,
           sum(taxable_amount) FILTER (WHERE good_or_service = 'S') AS base_s
      FROM fel.document_lines GROUP BY 1, 2
)
SELECT d.tenant_id, date_trunc('month', d.issue_date)::date AS periodo, d.issue_date AS fecha,
       d.dte_type AS tipo_dte, d.series AS serie, d.number AS numero, d.authorization_uuid AS autorizacion,
       d.receiver_nit AS nit_cliente, COALESCE(d.receiver_name, cu.name) AS nombre_cliente,
       d.status AS estado, (d.status = 'anulado') AS anulada,
       round(CASE WHEN d.status = 'anulado' THEN 0 ELSE s.sign * COALESCE(l.base_b, 0) END, 2) AS base_bienes,
       round(CASE WHEN d.status = 'anulado' THEN 0 ELSE s.sign * COALESCE(l.base_s, 0) END, 2) AS base_servicios,
       round(CASE WHEN d.status = 'anulado' THEN 0 ELSE s.sign * d.net_amount END, 2)          AS base_gravada,
       round(CASE WHEN d.status = 'anulado' THEN 0 ELSE s.sign * d.vat_amount END, 2)          AS iva_debito_fiscal,
       round(CASE WHEN d.status = 'anulado' THEN 0 ELSE s.sign * d.total END, 2)               AS total_documento,
       d.currency AS moneda, d.business_unit_id, d.id AS fel_document_id
  FROM fel.documents d
  CROSS JOIN LATERAL (SELECT CASE WHEN d.dte_type = 'NCRE' THEN -1 ELSE 1 END AS sign) s
  LEFT JOIN lines l          ON l.tenant_id = d.tenant_id AND l.document_id = d.id
  LEFT JOIN core.customers cu ON cu.tenant_id = d.tenant_id AND cu.id = d.customer_id
 WHERE d.direction = 'issued';

-- 12) Libro de Compras SAT (DTE recibidos): crédito fiscal deducible vs no deducible
--     (según la cuenta del gasto en fin.bills / fin.transactions / proveedor) y
--     retenciones que efectuamos como agente retenedor.
CREATE OR REPLACE VIEW analytics.v_sat_libro_compras
WITH (security_invoker = true) AS
WITH lines AS (
    SELECT tenant_id, document_id,
           sum(taxable_amount) FILTER (WHERE good_or_service = 'B') AS base_b,
           sum(taxable_amount) FILTER (WHERE good_or_service = 'S') AS base_s
      FROM fel.document_lines GROUP BY 1, 2
), ret AS (
    SELECT tenant_id, document_id,
           sum(amount) FILTER (WHERE tax_type = 'IVA') AS ret_iva,
           sum(amount) FILTER (WHERE tax_type = 'ISR') AS ret_isr
      FROM fel.withholdings WHERE role = 'withheld_by_us' AND document_id IS NOT NULL GROUP BY 1, 2
), base AS (
    SELECT d.*, s.sign,
           COALESCE(
             (SELECT bool_and(a.is_deductible) FROM fin.bills b JOIN fin.accounts a ON a.tenant_id = b.tenant_id AND a.id = b.account_id
               WHERE b.tenant_id = d.tenant_id AND b.fel_document_id = d.id),
             (SELECT bool_and(a.is_deductible) FROM fin.transactions t JOIN fin.accounts a ON a.tenant_id = t.tenant_id AND a.id = t.account_id
               WHERE t.tenant_id = d.tenant_id AND t.fel_document_id = d.id AND t.status <> 'void'),
             (SELECT a.is_deductible FROM core.suppliers sp JOIN fin.accounts a ON a.tenant_id = sp.tenant_id AND a.id = sp.default_account_id
               WHERE sp.tenant_id = d.tenant_id AND sp.id = d.supplier_id),
             true) AS deducible,
           d.dte_type IN ('FPEQ','RECI','RDON','NABN') AS sin_credito_fiscal
      FROM fel.documents d
      CROSS JOIN LATERAL (SELECT CASE WHEN d.dte_type = 'NCRE' THEN -1 ELSE 1 END AS sign) s
     WHERE d.direction = 'received'
)
SELECT b.tenant_id, date_trunc('month', b.issue_date)::date AS periodo, b.issue_date AS fecha,
       b.dte_type AS tipo_dte, b.series AS serie, b.number AS numero, b.authorization_uuid AS autorizacion,
       b.issuer_nit AS nit_proveedor, COALESCE(b.issuer_name, sp.name) AS nombre_proveedor,
       b.status AS estado, (b.status = 'anulado') AS anulada, (b.dte_type = 'FPEQ') AS pequeno_contribuyente,
       b.deducible,
       round(CASE WHEN b.status = 'anulado' THEN 0 ELSE b.sign * COALESCE(l.base_b, 0) END, 2) AS base_bienes,
       round(CASE WHEN b.status = 'anulado' THEN 0 ELSE b.sign * COALESCE(l.base_s, 0) END, 2) AS base_servicios,
       round(CASE WHEN b.status = 'anulado' THEN 0 ELSE b.sign * b.net_amount END, 2)          AS base_gravada,
       round(CASE WHEN b.status = 'anulado' THEN 0 ELSE b.sign * b.vat_amount END, 2)          AS iva_total,
       round(CASE WHEN b.status = 'anulado' OR b.sin_credito_fiscal OR NOT b.deducible THEN 0
                  ELSE b.sign * b.vat_amount END, 2)                                           AS credito_fiscal_deducible,
       round(CASE WHEN b.status = 'anulado' THEN 0
                  WHEN b.sin_credito_fiscal OR NOT b.deducible THEN b.sign * b.vat_amount ELSE 0 END, 2) AS iva_no_deducible,
       COALESCE(r.ret_iva, 0) AS retencion_iva,
       COALESCE(r.ret_isr, 0) AS retencion_isr,
       round(CASE WHEN b.status = 'anulado' THEN 0 ELSE b.sign * b.total END, 2)               AS total_documento,
       b.currency AS moneda, b.business_unit_id, b.id AS fel_document_id
  FROM base b
  LEFT JOIN lines l           ON l.tenant_id = b.tenant_id AND l.document_id = b.id
  LEFT JOIN ret r             ON r.tenant_id = b.tenant_id AND r.document_id = b.id
  LEFT JOIN core.suppliers sp ON sp.tenant_id = b.tenant_id AND sp.id = b.supplier_id;

-- 13) Saldo acumulado de prestaciones laborales por empleado
CREATE OR REPLACE VIEW analytics.v_labor_provisions_balance
WITH (security_invoker = true) AS
SELECT lp.tenant_id, e.id AS employee_id, e.full_name AS empleado, e.hire_date AS fecha_ingreso, e.is_active AS activo,
       COALESCE(sum(lp.signed_amount) FILTER (WHERE lp.provision_type = 'aguinaldo'), 0)     AS saldo_aguinaldo,
       COALESCE(sum(lp.signed_amount) FILTER (WHERE lp.provision_type = 'bono14'), 0)        AS saldo_bono14,
       COALESCE(sum(lp.signed_amount) FILTER (WHERE lp.provision_type = 'vacaciones'), 0)    AS saldo_vacaciones,
       COALESCE(sum(lp.signed_amount) FILTER (WHERE lp.provision_type = 'indemnizacion'), 0) AS saldo_indemnizacion,
       COALESCE(sum(lp.signed_amount), 0)                                                    AS saldo_total,
       COALESCE(sum(lp.amount) FILTER (WHERE lp.movement_type = 'accrual'), 0)               AS total_provisionado,
       COALESCE(sum(lp.amount) FILTER (WHERE lp.movement_type = 'payment'), 0)               AS total_pagado,
       max(lp.period_month)                                                                  AS ultimo_mes,
       count(*) FILTER (WHERE lp.status = 'draft')                                           AS movimientos_sin_contabilizar
  FROM acct.labor_provisions lp
  JOIN hr.employees e ON e.tenant_id = lp.tenant_id AND e.id = lp.employee_id
 WHERE lp.status <> 'cancelled'
 GROUP BY lp.tenant_id, e.id, e.full_name, e.hire_date, e.is_active;

-- 14) Libro Diario (pólizas contabilizadas con sus líneas y origen)
CREATE OR REPLACE VIEW analytics.v_libro_diario
WITH (security_invoker = true) AS
SELECT e.tenant_id, e.entry_date AS fecha, to_char(p.start_date, 'YYYY-MM') AS periodo,
       upper(left(e.entry_type, 3)) || '-' || to_char(p.start_date, 'YYYYMM') || '-' || lpad(e.entry_number::text, 5, '0') AS poliza,
       e.entry_type AS tipo, e.status AS estado, e.description AS concepto,
       l.line_no AS linea, a.code AS codigo, a.name AS cuenta, l.description AS detalle,
       l.debit_gtq AS debe, l.credit_gtq AS haber, e.currency AS moneda, e.fx_rate AS tipo_cambio,
       e.source_table AS origen, e.source_id AS origen_id, e.process_version, e.posted_by AS contabilizado_por,
       e.id AS journal_entry_id
  FROM acct.journal_entries e
  JOIN acct.fiscal_periods p ON p.tenant_id = e.tenant_id AND p.id = e.fiscal_period_id
  JOIN acct.journal_lines l  ON l.tenant_id = e.tenant_id AND l.journal_entry_id = e.id
  JOIN fin.accounts a        ON a.tenant_id = l.tenant_id AND a.id = l.account_id
 WHERE e.status IN ('posted','reversed');
