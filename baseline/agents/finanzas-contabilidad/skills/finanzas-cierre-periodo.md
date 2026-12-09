---
name: finanzas-cierre-periodo
description: "Cierre de periodo contable con depreciación, provisiones laborales y preparación de IVA."
scope: baseline
agent: finanzas-contabilidad
version: v0.2.0
process_key: contabilidad.cierre_periodo
catalog_area: contabilidad
sources:
  - "GUIA 1.6.6"
  - "ESQ erp_06_acct_logic.sql"
---

# finanzas-cierre-periodo

Cierre de periodo contable con depreciación, provisiones laborales y preparación de IVA.

## Pasos

1. Generar la depreciación del mes (`acct.generate_depreciation`).
2. Generar las provisiones laborales (`acct.generate_labor_provisions`).
3. Preparar la declaración de IVA (`acct.prepare_vat_filing`); presentarla requiere `file_tax_return`.
4. Cerrar el periodo (`acct.close_period`) con aprobación `close_period`.

## Pendientes

- PENDIENTE: Día del mes del cierre.
- PENDIENTE: Alcance fiscal para clientes nuevos (REQ 3.3).

## Fuentes

- GUIA 1.6.6
- ESQ erp_06_acct_logic.sql
