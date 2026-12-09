-- =============================================================================
-- VISTAS v2.4 · CRM comercial (security_invoker: respetan tenant y módulos)
--   v_crm_pipeline_summary          requiere 'crm'
--   v_crm_receivables_and_advances  requiere 'crm' + 'fin' (sin 'fin' devuelve 0 filas)
--   v_crm_engagement_profitability  requiere 'crm' + 'fin'
-- =============================================================================

-- Embudo por etapa: negocios abiertos, monto y monto ponderado, conversión y días promedio en la etapa
CREATE OR REPLACE VIEW analytics.v_crm_pipeline_summary
WITH (security_invoker = true) AS
WITH open_deals AS (
  SELECT tenant_id, stage_id, count(*) AS open_deals, sum(estimated_value_gtq) AS open_amount
    FROM crm.deals WHERE status = 'open' GROUP BY tenant_id, stage_id
), entered AS (
  SELECT h.tenant_id, h.to_stage_id AS stage_id, count(DISTINCT h.deal_id) AS deals_entered,
         count(DISTINCT h.deal_id) FILTER (WHERE d.status = 'won') AS deals_won_after
    FROM crm.deal_stage_history h JOIN crm.deals d ON d.tenant_id = h.tenant_id AND d.id = h.deal_id
   GROUP BY h.tenant_id, h.to_stage_id
), dwell AS (
  SELECT tenant_id, from_stage_id AS stage_id, round(avg(days_in_previous_stage), 2) AS avg_days_in_stage
    FROM crm.deal_stage_history WHERE from_stage_id IS NOT NULL AND days_in_previous_stage IS NOT NULL
   GROUP BY tenant_id, from_stage_id
), pipe AS (
  SELECT tenant_id, pipeline_id, count(*) FILTER (WHERE status = 'won') AS won, count(*) FILTER (WHERE status IN ('won','lost')) AS decided
    FROM crm.deals GROUP BY tenant_id, pipeline_id
)
SELECT s.tenant_id, p.id AS pipeline_id, p.code AS pipeline_code, p.name AS pipeline_name,
       s.id AS stage_id, s.sort_order, s.code AS stage_code, s.name AS stage_name, s.stage_kind, s.win_probability_pct, s.sla_days,
       COALESCE(o.open_deals, 0)                                         AS open_deals,
       COALESCE(o.open_amount, 0)::numeric(14,2)                         AS open_amount_gtq,
       round(COALESCE(o.open_amount, 0) * s.win_probability_pct / 100, 2) AS weighted_amount_gtq,
       COALESCE(e.deals_entered, 0)                                      AS deals_entered,
       COALESCE(e.deals_won_after, 0)                                    AS deals_won_after,
       CASE WHEN COALESCE(e.deals_entered, 0) > 0 THEN round(100.0 * e.deals_won_after / e.deals_entered, 1) END AS conversion_to_won_pct,
       w.avg_days_in_stage,
       (SELECT count(*) FROM crm.deals d WHERE d.tenant_id = s.tenant_id AND d.stage_id = s.id AND d.status = 'open'
           AND s.sla_days IS NOT NULL AND d.stage_entered_at < now() - make_interval(days => s.sla_days)) AS deals_over_sla,
       CASE WHEN pp.decided > 0 THEN round(100.0 * pp.won / pp.decided, 1) END AS pipeline_win_rate_pct
  FROM crm.pipeline_stages s
  JOIN crm.pipelines p ON p.tenant_id = s.tenant_id AND p.id = s.pipeline_id
  LEFT JOIN open_deals o ON o.tenant_id = s.tenant_id AND o.stage_id = s.id
  LEFT JOIN entered e ON e.tenant_id = s.tenant_id AND e.stage_id = s.id
  LEFT JOIN dwell w ON w.tenant_id = s.tenant_id AND w.stage_id = s.id
  LEFT JOIN pipe pp ON pp.tenant_id = s.tenant_id AND pp.pipeline_id = s.pipeline_id
 WHERE s.is_active;

-- Cobros por contrato: contratado, cobrado, anticipos en pasivo, saldo, facturado FEL, vencidos y próximo vencimiento
CREATE OR REPLACE VIEW analytics.v_crm_receivables_and_advances
WITH (security_invoker = true) AS
WITH pay AS (
  SELECT tenant_id, sales_order_id,
         sum(CASE WHEN payment_kind = 'reembolso' THEN -amount_gtq ELSE amount_gtq END) AS collected,
         sum(CASE WHEN payment_kind = 'reembolso' THEN -net_amount ELSE net_amount END)
           FILTER (WHERE revenue_treatment = 'advance_liability') AS advances_net,
         sum(CASE WHEN payment_kind = 'reembolso' THEN -amount_gtq ELSE amount_gtq END) FILTER (WHERE fel_document_id IS NOT NULL) AS invoiced,
         count(*) FILTER (WHERE journal_entry_id IS NULL) AS payments_unposted,
         max(payment_date) AS last_payment_date
    FROM crm.customer_payments WHERE status = 'confirmed' GROUP BY tenant_id, sales_order_id
), sch AS (
  SELECT tenant_id, sales_order_id,
         count(*) FILTER (WHERE status NOT IN ('paid','cancelled') AND due_date < CURRENT_DATE) AS overdue_installments,
         COALESCE(sum(amount - amount_paid) FILTER (WHERE status NOT IN ('paid','cancelled') AND due_date < CURRENT_DATE), 0) AS overdue_amount,
         min(due_date) FILTER (WHERE status NOT IN ('paid','cancelled')) AS next_due_date
    FROM crm.payment_schedules GROUP BY tenant_id, sales_order_id
)
SELECT o.tenant_id, o.id AS sales_order_id, o.order_number, o.title, o.order_kind, o.status AS order_status,
       o.customer_id, c.name AS customer_name, o.service_date, o.event_id,
       round(o.total * o.fx_rate, 2)                                  AS contracted_gtq,
       COALESCE(p.collected, 0)                                       AS collected_gtq,
       round(o.total * o.fx_rate, 2) - COALESCE(p.collected, 0)       AS balance_gtq,
       CASE WHEN o.revenue_recognized_at IS NULL THEN COALESCE(p.advances_net, 0) ELSE 0 END AS advances_liability_gtq,
       COALESCE(p.invoiced, 0)                                        AS fel_invoiced_gtq,
       COALESCE(p.collected, 0) - COALESCE(p.invoiced, 0)             AS collected_pending_fel_gtq,
       COALESCE(p.payments_unposted, 0)                               AS payments_without_entry,
       COALESCE(s.overdue_installments, 0)                            AS overdue_installments,
       COALESCE(s.overdue_amount, 0)                                  AS overdue_amount,
       s.next_due_date, p.last_payment_date,
       o.revenue_recognized_at, (o.revenue_recognized_at IS NOT NULL) AS revenue_recognized
  FROM crm.sales_orders o
  JOIN core.customers c ON c.tenant_id = o.tenant_id AND c.id = o.customer_id
  LEFT JOIN pay p ON p.tenant_id = o.tenant_id AND p.sales_order_id = o.id
  LEFT JOIN sch s ON s.tenant_id = o.tenant_id AND s.sales_order_id = o.id
 WHERE o.status <> 'draft'
   AND platform.has_module_access('fin');

-- Rentabilidad por evento o proyecto: ingreso neto, costos por tipo, margen, presupuesto vs real
CREATE OR REPLACE VIEW analytics.v_crm_engagement_profitability
WITH (security_invoker = true) AS
WITH st AS (
  SELECT tenant_id, engagement_id, count(*) AS staff_count,
         sum(labor_amount) AS staff_labor, sum(viaticos_total) AS staff_viaticos,
         sum(total_amount) FILTER (WHERE payment_status = 'paid') AS staff_paid
    FROM crm.engagement_staff WHERE payment_status <> 'cancelled' GROUP BY tenant_id, engagement_id
), ex AS (
  SELECT tenant_id, engagement_id,
         sum(net_amount) FILTER (WHERE expense_kind = 'insumos')    AS insumos,
         sum(net_amount) FILTER (WHERE source_kind = 'inventario')  AS insumos_from_inventory,
         sum(net_amount) FILTER (WHERE expense_kind = 'viaticos')   AS viaticos,
         sum(net_amount) FILTER (WHERE expense_kind = 'transporte') AS transporte,
         sum(net_amount) FILTER (WHERE expense_kind = 'alquiler')   AS alquiler,
         sum(net_amount) FILTER (WHERE expense_kind = 'montaje')    AS montaje,
         sum(net_amount) FILTER (WHERE expense_kind = 'comision')   AS comision,
         sum(net_amount) FILTER (WHERE expense_kind = 'otro')       AS otro,
         sum(net_amount) FILTER (WHERE is_billable_to_customer)     AS billable,
         sum(net_amount) AS expenses_total
    FROM crm.engagement_expenses WHERE status <> 'cancelled' GROUP BY tenant_id, engagement_id
), pay AS (
  SELECT tenant_id, sales_order_id, sum(CASE WHEN payment_kind = 'reembolso' THEN -amount_gtq ELSE amount_gtq END) AS collected
    FROM crm.customer_payments WHERE status = 'confirmed' GROUP BY tenant_id, sales_order_id
)
SELECT e.tenant_id, e.id AS engagement_id, e.name, e.engagement_kind, e.status, e.service_date, e.event_id,
       o.id AS sales_order_id, o.order_number, e.customer_id, c.name AS customer_name, e.business_unit_id, e.guests_count,
       round(o.net_amount * o.fx_rate, 2)                AS net_revenue_gtq,
       COALESCE(p.collected, 0)                          AS collected_gtq,
       COALESCE(x.insumos, 0)                            AS cost_insumos,
       COALESCE(x.insumos_from_inventory, 0)             AS cost_insumos_inventory,
       COALESCE(s.staff_labor, 0)                        AS cost_staff_labor,
       COALESCE(s.staff_viaticos, 0) + COALESCE(x.viaticos, 0) AS cost_viaticos,
       COALESCE(x.transporte, 0)                         AS cost_transporte,
       COALESCE(x.alquiler, 0)                           AS cost_alquiler,
       COALESCE(x.montaje, 0)                            AS cost_montaje,
       COALESCE(x.comision, 0)                           AS cost_comision,
       COALESCE(x.otro, 0)                               AS cost_otro,
       COALESCE(s.staff_labor, 0) + COALESCE(s.staff_viaticos, 0) + COALESCE(x.expenses_total, 0) AS total_cost,
       round(o.net_amount * o.fx_rate, 2) - (COALESCE(s.staff_labor, 0) + COALESCE(s.staff_viaticos, 0) + COALESCE(x.expenses_total, 0)) AS gross_margin,
       CASE WHEN o.net_amount > 0 THEN round(100 * (round(o.net_amount * o.fx_rate, 2)
            - (COALESCE(s.staff_labor, 0) + COALESCE(s.staff_viaticos, 0) + COALESCE(x.expenses_total, 0))) / round(o.net_amount * o.fx_rate, 2), 1) END AS gross_margin_pct,
       e.budget_revenue, e.budget_cost,
       (COALESCE(s.staff_labor, 0) + COALESCE(s.staff_viaticos, 0) + COALESCE(x.expenses_total, 0)) - e.budget_cost AS cost_vs_budget,
       round(q.estimated_margin * q.fx_rate, 2)          AS quoted_margin_gtq,
       COALESCE(s.staff_count, 0)                        AS staff_count,
       COALESCE(s.staff_paid, 0)                         AS staff_paid_gtq,
       COALESCE(x.billable, 0)                           AS billable_expenses
  FROM crm.engagements e
  JOIN crm.sales_orders o ON o.tenant_id = e.tenant_id AND o.id = e.sales_order_id
  JOIN crm.quotes q ON q.tenant_id = o.tenant_id AND q.id = o.quote_id
  JOIN core.customers c ON c.tenant_id = e.tenant_id AND c.id = e.customer_id
  LEFT JOIN st s ON s.tenant_id = e.tenant_id AND s.engagement_id = e.id
  LEFT JOIN ex x ON x.tenant_id = e.tenant_id AND x.engagement_id = e.id
  LEFT JOIN pay p ON p.tenant_id = e.tenant_id AND p.sales_order_id = o.id
 WHERE platform.has_module_access('fin');

COMMENT ON VIEW analytics.v_crm_pipeline_summary IS 'Embudo comercial por etapa: abiertos, monto ponderado, conversión a ganado, días promedio y SLA (v2.4)';
COMMENT ON VIEW analytics.v_crm_receivables_and_advances IS 'Cobros por contrato: cobrado, saldo, anticipos en pasivo, FEL, vencidos y próximo vencimiento (v2.4, requiere fin)';
COMMENT ON VIEW analytics.v_crm_engagement_profitability IS 'Rentabilidad por evento/proyecto: costos por tipo, personal, viáticos, margen y presupuesto (v2.4, requiere fin)';
