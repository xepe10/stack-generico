---
name: ceo-chequeo-respaldo-pos
description: "Chequeo semanal de que el respaldo del POS está en su carpeta."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.respaldo_pos
catalog_area: orquestador
params: [pos, carpeta_respaldos_pos]
sources:
  - "REQ 2.2 punto 4, 4.k"
  - "GUIA 2.2 paso 18"
  - "PERFIL-Caja"
---

# ceo-chequeo-respaldo-pos

Chequeo semanal de que el respaldo del POS está en su carpeta.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{pos}`
- `{carpeta_respaldos_pos}`

## Pasos

1. Una vez por semana, revisar la carpeta de respaldos del {pos} indicada en `client.yaml`.
2. Si falta el respaldo de la semana, avisar al dueño y al responsable del POS.

## Pendientes

- PENDIENTE: Dueño del chequeo: REQ 4.k lo pone en el CEO y el perfil de Caja en Caja.
- PENDIENTE: Día y hora del chequeo.

## Fuentes

- REQ 2.2 punto 4, 4.k
- GUIA 2.2 paso 18
- PERFIL-Caja
