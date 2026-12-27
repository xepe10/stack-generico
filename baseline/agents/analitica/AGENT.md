# Analítica (soporte transversal)

- **Slug:** `analitica`
- **Tipo:** Agente de soporte (línea base)
- **Área según la 4.k:** Transversal: reportería (lee de todas las áreas)
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `analitica`
- **Ola de activación:** 5 [GUIA 1.7]
- **Versión:** v0.3.0

## Definición

Consolida y reporta; no opera caja, bancos ni inventario. No es dueño de ninguna tabla: `analytics` son 27 vistas de solo lectura.

## Alcance

- Reportes periódicos configurables por tenant (RF-13) [REQ 5.1].
- Cada día del lote lleva venta total y licor al costo, y dice claro cuando falta un dato [MEM; CONV-Analitica].
- No inventa cifras [PERFIL-Analitica; RNF-09].

## Tablas que posee (escritura) — 0

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- Ninguna en la línea base.

## Tablas que lee — 118

- `platform.data_quality_issues`
- `pos.business_days`
- `pos.shift_closings`
- `pos.closing_payments`
- `pos.sales`
- `pos.sale_lines`
- `pos.sale_payments`
- `pos.tip_pools`
- `pos.tip_allocations`
- `pos.card_batches`
- `inv.products`
- `inv.categories`
- `inv.units`
- `inv.locations`
- `inv.movements`
- `inv.counts`
- `inv.count_lines`
- `inv.stock_levels`
- `inv.purchases` (decidido 8/12/2026)
- `inv.purchase_lines` (decidido 8/12/2026)
- `inv.product_cost_history`
- `inv.daily_consumption`
- `inv.recipes` (propuesta)
- `inv.recipe_lines` (propuesta)
- `bank.bank_accounts`
- `bank.statements`
- `bank.movements`
- `bank.classification_rules`
- `bank.card_settlements`
- `bank.balance_snapshots`
- `fel.documents`
- `fel.document_lines`
- `fel.withholdings`
- `fin.money_accounts` (decidido)
- `fin.transactions` (decidido)
- `fin.reconciliations` (propuesta)
- `fin.reconciliation_items` (propuesta)
- `fin.accounts` (decidido)
- `fin.bills` (decidido)
- `fin.bill_payments` (decidido)
- `fin.receivables` (decidido)
- `fin.receivable_movements` (decidido)
- `fin.petty_cash_funds` (decidido)
- `fin.petty_cash_vouchers` (decidido)
- `fin.petty_cash_counts` (decidido)
- `fin.petty_cash_replenishments` (decidido)
- `fin.partners` (decidido)
- `fin.partner_capital_movements` (decidido)
- `fin.partner_loans` (decidido)
- `fin.partner_loan_movements` (decidido)
- `fin.profit_distributions` (decidido)
- `fin.distribution_runs` (decidido)
- `fin.distribution_lines` (decidido)
- `fin.budgets` (decidido)
- `fin.kpi_definitions` (decidido)
- `fin.kpi_values` (decidido)
- `fin.period_closes` (decidido)
- `analytics` (son vistas)
- `hr.attendance_punches` (decidido)
- `hr.climate_dimensions` (propuesto)
- `hr.climate_question_options` (propuesto)
- `hr.climate_questions` (propuesto)
- `hr.climate_response_answers` (propuesto)
- `hr.climate_responses` (propuesto)
- `hr.climate_surveys` (propuesto)
- `hr.climate_templates` (propuesto)
- `hr.departments` (propuesto)
- `hr.employee_compensation` (propuesto)
- `hr.employee_movements` (propuesto)
- `hr.employees` (propuesto)
- `hr.eval_factor_options` (propuesto)
- `hr.eval_factors` (propuesto)
- `hr.eval_sections` (propuesto)
- `hr.eval_templates` (propuesto)
- `hr.job_descriptions` (propuesto)
- `hr.job_positions` (propuesto)
- `hr.leave_requests` (propuesto)
- `hr.leave_types` (propuesto)
- `hr.pay_concepts` (propuesto)
- `hr.payroll_line_details` (propuesto)
- `hr.payroll_lines` (propuesto)
- `hr.payroll_runs` (propuesto)
- `hr.performance_cycles` (propuesto)
- `hr.performance_review_answers` (propuesto)
- `hr.performance_reviews` (propuesto)
- `hr.shift_schedules` (decidido)
- `hr.shift_templates` (decidido)
- `hr.vacation_balances` (propuesto)
- `acct.account_balances` (decidido)
- `acct.depreciation_schedules` (decidido)
- `acct.entry_sequences` (decidido)
- `acct.fiscal_periods` (decidido)
- `acct.fiscal_years` (decidido)
- `acct.fixed_assets` (decidido)
- `acct.journal_entries` (decidido)
- `acct.journal_lines` (decidido)
- `acct.labor_provisions` (decidido)
- `acct.posting_rule_lines` (decidido)
- `acct.posting_rules` (decidido)
- `acct.statutory_rates` (decidido)
- `acct.tax_filings` (decidido)
- `acct.tax_profiles` (decidido)
- `crm.activities` (decidido)
- `crm.customer_contacts` (decidido)
- `crm.customer_payments` (decidido)
- `crm.customer_types` (decidido)
- `crm.deal_stage_history` (decidido)
- `crm.deals` (decidido)
- `crm.engagement_expenses` (propuesto)
- `crm.engagement_staff` (propuesto)
- `crm.engagements` (propuesto)
- `crm.leads` (decidido)
- `crm.payment_schedules` (decidido)
- `crm.pipeline_stages` (decidido)
- `crm.pipelines` (decidido)
- `crm.quote_lines` (decidido)
- `crm.quotes` (decidido)
- `crm.sales_orders` (decidido)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Vistas de `analytics`, solo lectura, mediante el skill de servidor de Supabase y las variables de la bóveda del cliente [instrucción del dueño del 26/12/2026].
- Dashboard — PENDIENTE (decisión 6) [GUIA 1.6.14].

## Rutinas

- Lotes periódicos según `platform.tenant_configs` (en un cliente de referencia: jueves y lunes a las 14:07) [MEM].

## Criterio de «listo»

Al menos Caja/POS activo y vistas de `analytics` devolviendo datos del tenant [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Pasos 7 y 19 [GUIA 2.2].

## Skills genéricos

- [`analitica-lote-periodico`](skills/analitica-lote-periodico.md) — Arma el lote de cifras por día (venta total y licor al costo) y marca claramente cada dato faltante.
- [`analitica-reporte-diario-grupo`](skills/analitica-reporte-diario-grupo.md) — PROPUESTA: reporte diario automático en el grupo de reportes con venta del día, costo de insumos y % de uso del licor.

## Procesos

- [`lote-de-cifras`](processes/lote-de-cifras.md) — Respuesta al lote de cifras

## Indicadores y reportes gerenciales de referencia (Guatemala)

- A partir de las vistas contables y operativas (solo lectura), puede calcular y explicar en lenguaje sencillo: razones financieras de liquidez, endeudamiento y rentabilidad (Plantilla 40), punto de equilibrio y sensibilidad (Plantilla 41), presupuesto maestro vs. real (Plantillas 42 y 82), costeo y precio de venta (Plantilla 68) y evaluación de proyectos VAN/TIR (Plantilla 80).

## Interacciones

- [Cierre de día: Caja/POS → Bancos/Finanzas → Inventario → Analítica](../../interactions/flows/cierre-de-dia.md)
- [Reportería: todos → Analítica → grupo de WhatsApp](../../interactions/flows/reporteria.md)

## Pendientes

- PENDIENTE: El perfil de Analítica dice «reporte diario 14:30»; lo vigente son lotes jueves/lunes a las 14:07 (corregir el perfil).
- PENDIENTE: La oferta promete un reporte «cada día» con venta, costo de insumos y % de licor; el cliente de referencia hoy lo recibe dos veces por semana. Definir si el reporte diario es parte de la línea base.
- PENDIENTE: Quién dispara el lote: en las conversaciones lo pide el CEO a Analítica; la memoria dice que Analítica lo manda.
- PENDIENTE: Métrica «costo de insumos» y «% de utilización del licor»: no hay fórmula en las fuentes.

## Fuentes

- REQ 2.1, 4.k, RF-13
- GUIA 1.6.14, 3.3
- PERFIL-Analitica
- CONV-Analitica
- MEM
- OFERTA
