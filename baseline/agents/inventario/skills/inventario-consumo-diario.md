---
name: inventario-consumo-diario
description: "Calcula el consumo al costo por día de negocio desde el kardex del {sistema_inventario}, aplicando la regla de atribución de fecha del cliente."
scope: baseline
agent: inventario
version: v0.2.0
process_key: inventario.consumo_diario
catalog_area: inventario
params: [sistema_inventario, familias_reportadas]
sources:
  - "REQ 2.1, 2.2 punto 6, RF-09, RF-10"
  - "GUIA 1.6.4, 3.2"
  - "ESQ erp_01 (date_attribution_rules), inv.attributed_business_date"
  - "CONV-Inventario"
---

# inventario-consumo-diario

Calcula el consumo al costo por día de negocio desde el kardex del {sistema_inventario}, aplicando la regla de atribución de fecha del cliente.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{sistema_inventario}`
- `{familias_reportadas}`

## Pasos

1. Leer la regla vigente en `platform.date_attribution_rules` (`offset_days`, `carry_forward_empty`).
2. Extraer del {sistema_inventario} los movimientos de consumo de la fecha que corresponde según la regla.
3. Calcular el costo como cantidad consumida × costo unitario del kardex y agrupar por familia (por ejemplo, licor).
4. Si el filtro sale vacío y `carry_forward_empty` es verdadero, no reportar cero: decir que el consumo pasa al siguiente conteo.
5. Guardar en `inv.daily_consumption` y mandar a Analítica el consumo al costo del día, con los faltantes dichos claro.

## Reglas

- La regla de fecha vive en `platform.date_attribution_rules`, nunca en las instrucciones (2.2 punto 6).
- No inventar cantidades.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.1, 2.2 punto 6, RF-09, RF-10
- GUIA 1.6.4, 3.2
- ESQ erp_01 (date_attribution_rules), inv.attributed_business_date
- CONV-Inventario
