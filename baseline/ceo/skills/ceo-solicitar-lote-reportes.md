---
name: ceo-solicitar-lote-reportes
description: "Pide a Analítica las cifras del lote (venta total y licor al costo por día) y se las reenvía al dueño."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.lote_reportes
catalog_area: orquestador
params: [dias_lote, hora_lote, destinatarios_reportes]
sources:
  - "CONV-Analitica (solicitudes del CEO del 2/11 al 7/12/2026)"
  - "REQ 2.1, 4.k (flujo Analítica → CEO → Dueño)"
  - "MEM"
---

# ceo-solicitar-lote-reportes

Pide a Analítica las cifras del lote (venta total y licor al costo por día) y se las reenvía al dueño.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{dias_lote}`
- `{hora_lote}`
- `{destinatarios_reportes}`

## Pasos

1. En el día y la hora del lote (`platform.tenant_configs`), pedir a Analítica, para cada día del periodo, solo (1) la venta total de Caja/POS y (2) el consumo de licor al costo de Inventario, y que indique cualquier dato faltante.
2. Si hubo una caída conocida (por ejemplo, WhatsApp desconectado), avisarla en la solicitud.
3. Si un lote anterior no corrió, pedir también sus días.
4. Reenviar al dueño la respuesta tal cual, con los faltantes marcados.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- CONV-Analitica (solicitudes del CEO del 2/11 al 7/12/2026)
- REQ 2.1, 4.k (flujo Analítica → CEO → Dueño)
- MEM
