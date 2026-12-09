---
name: compras-orden-de-compra
description: "Crea y da seguimiento a la orden de compra (draft → ordered) y su envío al proveedor."
scope: baseline
agent: compras
version: v0.2.0
process_key: compras.orden
catalog_area: extension
sources:
  - "REQ 4.k, Anexo A"
  - "GUIA 1.6.5"
  - "ESQ erp_03 (inv.purchases.status)"
---

# compras-orden-de-compra

Crea y da seguimiento a la orden de compra (draft → ordered) y su envío al proveedor.

## Pasos

1. Crear la orden en `inv.purchases` (`draft`) con sus líneas en `inv.purchase_lines`.
2. Con el OK del dueño, pasarla a `ordered` con `order_date`.
3. Enviar la orden al proveedor por el canal definido, con aprobación `send_external_message`.
4. Dar seguimiento a órdenes `ordered` no recibidas.

## Pendientes

- PENDIENTE: Canal de envío a proveedores.
- PENDIENTE: Presupuesto de compra: sin tabla en la línea base.

## Fuentes

- REQ 4.k, Anexo A
- GUIA 1.6.5
- ESQ erp_03 (inv.purchases.status)
