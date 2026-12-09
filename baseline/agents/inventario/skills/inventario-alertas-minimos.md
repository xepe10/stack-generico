---
name: inventario-alertas-minimos
description: "Detecta productos bajo el mínimo y avisa a Compras."
scope: baseline
agent: inventario
version: v0.2.0
process_key: inventario.alertas_minimos
catalog_area: inventario
sources:
  - "REQ RF-10, 4.k"
  - "GUIA 1.6.4, 3.4"
  - "PERFIL-Inventario"
---

# inventario-alertas-minimos

Detecta productos bajo el mínimo y avisa a Compras.

## Pasos

1. Comparar `inv.stock_levels` con `inv.products.min_stock`.
2. Por cada producto bajo el mínimo o con stock crítico, avisar a Compras con SKU, existencia y mínimo.

## Pendientes

- PENDIENTE: Frecuencia por cliente; en un cliente de referencia hoy no se revisan mínimos, solo consumo (CONV-Inventario 24/11/2026).

## Fuentes

- REQ RF-10, 4.k
- GUIA 1.6.4, 3.4
- PERFIL-Inventario
