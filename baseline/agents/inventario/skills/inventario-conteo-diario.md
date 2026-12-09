---
name: inventario-conteo-diario
description: "Registra el conteo físico (o los ajustes que lo reflejan) del día y avisa cuando no se hizo."
scope: baseline
agent: inventario
version: v0.2.0
process_key: inventario.conteo
catalog_area: inventario
params: [sistema_inventario, hora_revision_conteo]
sources:
  - "REQ 4.k (conteos de Inventario)"
  - "ESQ erp_03 (inv.counts.status empty)"
  - "OFERTA (resultado «procesos auditables con avisos»)"
  - "CONV-Inventario"
---

# inventario-conteo-diario

Registra el conteo físico (o los ajustes que lo reflejan) del día y avisa cuando no se hizo.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{sistema_inventario}`
- `{hora_revision_conteo}`

## Pasos

1. Revisar si existe el conteo o los ajustes del día en el {sistema_inventario}.
2. Registrar el conteo en `inv.counts` / `inv.count_lines`; si no hubo, marcarlo `empty`.
3. Si no se hizo el conteo, avisar al grupo de Inventario (propuesta) y al dueño.

## Pendientes

- PENDIENTE: Hora de revisión por cliente.
- PENDIENTE: El aviso automático al grupo de Inventario es una promesa de la oferta; no corre hoy en un cliente de referencia.

## Fuentes

- REQ 4.k (conteos de Inventario)
- ESQ erp_03 (inv.counts.status empty)
- OFERTA (resultado «procesos auditables con avisos»)
- CONV-Inventario
