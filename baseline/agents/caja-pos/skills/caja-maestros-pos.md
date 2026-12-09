---
name: caja-maestros-pos
description: "Mantiene el menú, combos y modificadores del POS, los métodos de pago, las unidades de negocio y el tipo de cambio."
scope: baseline
agent: caja-pos
version: v0.2.0
process_key: caja.maestros
catalog_area: caja
sources:
  - "REQ 4.k (decisión 8/12/2026)"
  - "GUIA 1.6.3, 2.2 pasos 3, 12 y 15, 3.2"
---

# caja-maestros-pos

Mantiene el menú, combos y modificadores del POS, los métodos de pago, las unidades de negocio y el tipo de cambio.

## Pasos

1. Cargar el menú con precios, combos y modificadores (paso 15 del onboarding) en `pos.menu_items` y relacionadas.
2. Registrar los métodos de pago en `core.payment_methods` con `kind` válido, procesador y comisión indicados por el cliente, ligados a su cuenta de dinero.
3. Registrar unidades de negocio (`core.business_units`) y tipo de cambio (`core.fx_rates`).

## Reglas

- Procesador y comisión nunca se suponen.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k (decisión 8/12/2026)
- GUIA 1.6.3, 2.2 pasos 3, 12 y 15, 3.2
