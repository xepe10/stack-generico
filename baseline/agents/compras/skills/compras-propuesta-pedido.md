---
name: compras-propuesta-pedido
description: "Analiza niveles de inventario y arma la propuesta de pedido a proveedores."
scope: baseline
agent: compras
version: v0.2.0
process_key: compras.propuesta
catalog_area: extension
sources:
  - "REQ 4.k (decisión 8/12/2026)"
  - "GUIA 1.6.5"
  - "PERFIL-Inventario (propone pedidos con confirmación del dueño)"
---

# compras-propuesta-pedido

Analiza niveles de inventario y arma la propuesta de pedido a proveedores.

## Pasos

1. Leer `inv.stock_levels`, `inv.products` (mínimos, proveedor por defecto) y las alertas de Inventario.
2. Armar la propuesta por proveedor con productos y cantidades.
3. Pedir confirmación al dueño antes de crear o enviar la orden.

## Reglas

- No emitir compras sin confirmación del dueño.

## Pendientes

- PENDIENTE: Regla de cantidad sugerida (no está en las fuentes).

## Fuentes

- REQ 4.k (decisión 8/12/2026)
- GUIA 1.6.5
- PERFIL-Inventario (propone pedidos con confirmación del dueño)
