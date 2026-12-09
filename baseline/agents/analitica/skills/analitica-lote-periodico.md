---
name: analitica-lote-periodico
description: "Arma el lote de cifras por día (venta total y licor al costo) y marca claramente cada dato faltante."
scope: baseline
agent: analitica
version: v0.2.0
process_key: analitica.lote
catalog_area: analitica
params: [dias_lote, metricas_lote]
sources:
  - "REQ 2.1, RF-13"
  - "CONV-Analitica (respuestas a lotes nov–dic 2026)"
  - "PERFIL-Analitica"
  - "MEM"
---

# analitica-lote-periodico

Arma el lote de cifras por día (venta total y licor al costo) y marca claramente cada dato faltante.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{dias_lote}`
- `{metricas_lote}`

## Pasos

1. Para cada día del periodo, tomar la venta total registrada por Caja/POS.
2. Tomar el consumo de licor al costo de Inventario.
3. Si falta un dato, escribir «FALTA» y por qué (por ejemplo, sesión del sistema de inventario caducada); si el consumo de una noche quedó sumado al siguiente conteo, decirlo.
4. Responder solo con lo pedido.

## Reglas

- No inventa cifras ni reparte consumos entre noches.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.1, RF-13
- CONV-Analitica (respuestas a lotes nov–dic 2026)
- PERFIL-Analitica
- MEM
