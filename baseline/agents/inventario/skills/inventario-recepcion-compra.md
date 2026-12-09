---
name: inventario-recepcion-compra
description: "Recibe un pedido, valida lo que entra contra la orden y carga el inventario."
scope: baseline
agent: inventario
version: v0.2.0
process_key: inventario.recepcion
catalog_area: inventario
sources:
  - "REQ 4.k (decisión 8/12/2026, brechas), Anexo A"
  - "GUIA 1.6.4"
---

# inventario-recepcion-compra

Recibe un pedido, valida lo que entra contra la orden y carga el inventario.

## Pasos

1. Tomar la orden `ordered` de `inv.purchases` (pendiente de recibir).
2. Validar cantidades y productos recibidos contra `inv.purchase_lines`.
3. Actualizar solo `received_date` y `status = received` en `inv.purchases`.
4. Cargar al inventario con movimientos `purchase` en `inv.movements` ligados por `purchase_id`.
5. Reportar diferencias a Compras; no modificar las líneas de la orden.

## Reglas

- `inv.purchases` e `inv.purchase_lines` son de Compras; Inventario solo toca los campos de recepción.

## Pendientes

- PENDIENTE: No hay tabla de recepción separada (brecha).

## Fuentes

- REQ 4.k (decisión 8/12/2026, brechas), Anexo A
- GUIA 1.6.4
