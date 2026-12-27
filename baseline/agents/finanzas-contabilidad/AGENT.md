# Finanzas y Contabilidad

- **Slug:** `finanzas-contabilidad`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Finanzas y contabilidad
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `contabilidad`
- **Ola de activación:** 1 [GUIA 1.7]
- **Versión:** v0.3.0

## Definición

Parte financiera: contabilidad formal, impuestos y declaraciones SAT, tesorería, flujo de caja, cuentas por pagar y cobrar, caja chica, presupuesto, indicadores y cierres de periodo. Incluye las provisiones laborales. Bancos y Facturación son sus sub-roles de soporte.

## Alcance

- Tesorería: libro de caja y cuentas de dinero (`fin.money_accounts`, `fin.transactions`) [Anexo A].
- Cuentas por pagar y cobrar, caja chica, presupuestos, KPI y cierres de periodo [Anexo A].
- Todo `acct`, incluidas las provisiones laborales (decidido 8/12/2026) [REQ 4.k].

## Tablas que posee (escritura) — 29

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `fin.money_accounts` (decidido)
- `fin.transactions` (decidido)
- `fin.accounts` (decidido)
- `fin.bills` (decidido)
- `fin.bill_payments` (decidido)
- `fin.receivables` (decidido)
- `fin.receivable_movements` (decidido)
- `fin.petty_cash_funds` (decidido)
- `fin.petty_cash_vouchers` (decidido)
- `fin.petty_cash_counts` (decidido)
- `fin.petty_cash_replenishments` (decidido)
- `fin.budgets` (decidido)
- `fin.kpi_definitions` (decidido)
- `fin.kpi_values` (decidido)
- `fin.period_closes` (decidido)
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

## Tablas que lee — 7

- `fin.partners` (decidido)
- `fin.partner_capital_movements` (decidido)
- `fin.partner_loans` (decidido)
- `fin.partner_loan_movements` (decidido)
- `fin.profit_distributions` (decidido)
- `fin.distribution_runs` (decidido)
- `fin.distribution_lines` (decidido)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Ninguna propia obligatoria; usa lo que traen Bancos, Facturación y Caja/POS [GUIA 1.6.6].
- En transición: {app_finanzas} (decisión 5) [GUIA 1.6.6].

## Rutinas

- Cierre de periodo (`acct.close_period`, aprobación `close_period`) [GUIA 1.6.6].
- Depreciación mensual (`acct.generate_depreciation`) y provisiones laborales (`acct.generate_labor_provisions`) [GUIA 1.6.6].
- Preparación y conciliación de declaraciones SAT/Municipales de Guatemala (IVA SAT-2237/SAT-2046, ISR SAT-1311/1361/1411/1331/1321, ISO SAT-1608, IUSI, Timbres, Circulación) según `baseline/processes/calendario-fiscal-gt.md`; presentar requiere `file_tax_return` [GUIA 1.6.6; Kit Contable GT 2026].

## Criterio de «listo»

Perfil fiscal, tasas sembradas, ejercicio abierto, catálogo de cuentas cargado, cuentas de dinero con saldo de apertura y póliza de apertura aprobada (o faltante con visto bueno del dueño) [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Pasos 2, 8, 9 y 18 ({app_finanzas} u otra app) [GUIA 2.2].

## Skills genéricos

- [`finanzas-cuentas-por-pagar`](skills/finanzas-cuentas-por-pagar.md) — Registra la cuenta por pagar de una compra o gasto ligada a su DTE recibido y gestiona su pago con aprobación.
- [`finanzas-cierre-periodo`](skills/finanzas-cierre-periodo.md) — Cierre de periodo contable con depreciación, provisiones laborales y preparación de IVA.
- [`finanzas-tesoreria`](skills/finanzas-tesoreria.md) — Lleva el libro de caja, cuentas de dinero, caja chica, préstamos, presupuesto y flujo proyectado.
- [`finanzas-impuestos-gt`](skills/finanzas-impuestos-gt.md) — Prepara, concilia y controla declaraciones e impuestos de Guatemala (IVA, ISR, ISO, retenciones, FESP, IUSI, timbres y circulación).
- [`finanzas-libros-y-estados-financieros`](skills/finanzas-libros-y-estados-financieros.md) — Mantiene el catálogo NIIF PYMES, libros legales, depreciaciones Art. 28 y estados financieros.

## Procesos

- [`cuenta-por-pagar`](processes/cuenta-por-pagar.md) — Cuenta por pagar
- [`declaraciones-y-obligaciones-fiscales-gt`](processes/declaraciones-y-obligaciones-fiscales-gt.md) — Declaraciones y obligaciones fiscales de Guatemala
- [`estados-financieros-y-libros-contables`](processes/estados-financieros-y-libros-contables.md) — Libros contables y estados financieros (NIIF PYMES) desde compra y DTE recibido
- [`cierre-de-periodo`](processes/cierre-de-periodo.md) — Cierre de periodo mensual

## Interacciones

- [Cierre de día: Caja/POS → Bancos/Finanzas → Inventario → Analítica](../../interactions/flows/cierre-de-dia.md)
- [Compras: Inventario → Compras → Proveedor → Inventario → Finanzas y Facturación](../../interactions/flows/compras.md)
- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)

## Pendientes

- PENDIENTE: Si la contabilidad fiscal entra en alcance para clientes nuevos (REQ 3.3 la deja fuera; la línea base trae `acct`) [GUIA 1.5].
- PENDIENTE: Plantilla de catálogo de cuentas para clientes sin uno [GUIA 4.3 #13].
- PENDIENTE: Si {app_finanzas} sigue como herramienta o se reemplaza (decisión 5).
- PENDIENTE: Días del mes en que corren el cierre, la depreciación y las provisiones (no están en las fuentes).

## Fuentes

- REQ 4.k (decisiones 7/12 y 8/12/2026), Anexo A, 3.3
- GUIA 1.5, 1.6.6, 2.2, 3.3
- MEM
