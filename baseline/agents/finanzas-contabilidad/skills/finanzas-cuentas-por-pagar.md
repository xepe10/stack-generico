---
name: finanzas-cuentas-por-pagar
description: "Registra la cuenta por pagar de una compra o gasto ligada a su DTE recibido y gestiona su pago con aprobación."
scope: baseline
agent: finanzas-contabilidad
version: v0.2.0
process_key: contabilidad.cxp
catalog_area: contabilidad
sources:
  - "REQ 4.k (cuentas por pagar en Finanzas), Anexo A"
  - "ESQ erp_04 (fin.bills.fel_document_id, purchase_id), erp_01 (pay_bill)"
---

# finanzas-cuentas-por-pagar

Registra la cuenta por pagar de una compra o gasto ligada a su DTE recibido y gestiona su pago con aprobación.

## Pasos

1. Al recibir de Facturación un DTE recibido vinculado a proveedor, crear `fin.bills` con `supplier_id`, `fel_document_id` y, si aplica, `purchase_id`.
2. Dar seguimiento al vencimiento (`due_date`).
3. El pago requiere aprobación `pay_bill` y se registra en `fin.bill_payments`.

## Pendientes

- PENDIENTE: Disparador exacto (al llegar el DTE o al recibir la compra): no está definido.

## Fuentes

- REQ 4.k (cuentas por pagar en Finanzas), Anexo A
- ESQ erp_04 (fin.bills.fel_document_id, purchase_id), erp_01 (pay_bill)
