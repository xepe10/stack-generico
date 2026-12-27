---
name: finanzas-cierre-periodo
description: "Cierre de periodo contable con conciliación de libros, depreciación Art. 28, provisiones laborales, preparación de declaraciones SAT y estados financieros."
scope: baseline
agent: finanzas-contabilidad
version: v0.3.0
process_key: contabilidad.cierre_periodo
catalog_area: contabilidad
sources:
  - "GUIA 1.6.6"
  - "ESQ erp_06_acct_logic.sql"
  - "Kit Contable Guatemala 2026 (Plantillas 60, 85, 89)"
---

# finanzas-cierre-periodo

Cierre de periodo contable con conciliación de libros, depreciación Art. 28, provisiones laborales, preparación de declaraciones SAT y estados financieros.

## Pasos

1. Seguir el checklist completo en `baseline/templates/guatemala/checklist-cierre-mensual.md` (confirmar DTE/libros con `facturacion`, conciliación bancaria con `bancos`, cierres con `caja-pos` y planilla con `rrhh`).
2. Generar la depreciación del mes (`acct.generate_depreciation`) según tasas máximas Art. 28.
3. Generar las provisiones laborales (`acct.generate_labor_provisions`: Bono 14 8.33%, aguinaldo 8.33%, vacaciones 4.17%, indemnización 8.33%).
4. Conciliar Libros vs. Declaraciones y preparar IVA (`acct.prepare_vat_filing`) más ISR/retenciones/ISO aplicables (`finanzas-impuestos-gt`); presentar requiere aprobación `file_tax_return`.
5. Cerrar el periodo (`acct.close_period`) con aprobación `close_period` y entregar estados financieros mensuales.

## Pendientes

- PENDIENTE: Día exacto de corte interno por cliente (se define en onboarding).

## Fuentes

- GUIA 1.6.6
- ESQ erp_06_acct_logic.sql
- Kit Contable Guatemala 2026 (Plantillas 60, 85, 89)
