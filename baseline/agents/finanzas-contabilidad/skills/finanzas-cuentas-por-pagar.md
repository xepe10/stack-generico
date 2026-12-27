---
name: finanzas-cuentas-por-pagar
description: "Registra cuentas por pagar ligadas a su DTE recibido, clasifica gastos deducibles/no deducibles, calcula retenciones de ISR/IVA al pagar y gestiona el pago con aprobación."
scope: baseline
agent: finanzas-contabilidad
version: v0.3.0
process_key: contabilidad.cxp
catalog_area: contabilidad
sources:
  - "REQ 4.k (cuentas por pagar en Finanzas), Anexo A"
  - "ESQ erp_04 (fin.bills.fel_document_id, purchase_id), erp_01 (pay_bill)"
  - "Kit Contable Guatemala 2026 (Plantillas 08, 09, 16, 18, 20, 56)"
---

# finanzas-cuentas-por-pagar

Registra cuentas por pagar ligadas a su DTE recibido, clasifica gastos deducibles/no deducibles, calcula retenciones de ISR/IVA al pagar y gestiona el pago con aprobación.

## Pasos

1. Al recibir de Facturación un DTE recibido vinculado a proveedor, crear `fin.bills` con `supplier_id`, `fel_document_id` y, si aplica, `purchase_id`.
2. Clasificar el gasto como deducible o no deducible (cuenta `6.1.20`) y dar seguimiento a la antigüedad de saldos y vencimiento (`due_date`).
3. Al preparar el pago, verificar si aplica retención:
   - Proveedor en ISR Opcional Simplificado (base sin IVA > Q2,500 editable): retener ISR (5% hasta Q30,000 / 7% excedente) y emitir constancia (SAT-1331).
   - Agente de retención de IVA (si aplica al cliente): retener IVA según porcentaje vigente (Decreto 20-2006) y emitir constancia.
   - Proveedor sin factura (Factura Especial FESP) o no residente: aplicar retenciones correspondientes y descontarlas del neto a pagar.
4. Pedir aprobación `pay_bill` mostrando monto bruto, retenciones y neto a transferir, y registrar el pago en `fin.bill_payments`.

## Pendientes

- PENDIENTE: Disparador exacto (al llegar el DTE o al recibir la compra): se confirma con el cliente en onboarding.

## Fuentes

- REQ 4.k, Anexo A, ESQ erp_04, erp_01
- Kit Contable Guatemala 2026 (Plantillas 08, 09, 16, 18, 20, 56)
