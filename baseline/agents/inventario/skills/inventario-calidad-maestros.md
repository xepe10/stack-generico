---
name: inventario-calidad-maestros
description: "Reporta datos maestros sospechosos sin corregirlos solo."
scope: baseline
agent: inventario
version: v0.2.0
process_key: inventario.calidad_maestros
catalog_area: inventario
sources:
  - "REQ 2.2 punto 5, RF-11"
  - "GUIA 3.2"
  - "CONV-Inventario (Campari a Q0.01; positivos cargados como ajuste)"
---

# inventario-calidad-maestros

Reporta datos maestros sospechosos sin corregirlos solo.

## Pasos

1. Detectar costo cero o Q0.01 (`cost_zero_or_min`), SKU sin categoría (`missing_category`) y existencia negativa (`negative_stock`).
2. Registrarlos en `platform.data_quality_issues` y reportarlos al dueño.
3. Reportar ingresos cargados como ajuste en vez de compra y pedir confirmación.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.2 punto 5, RF-11
- GUIA 3.2
- CONV-Inventario (Campari a Q0.01; positivos cargados como ajuste)
