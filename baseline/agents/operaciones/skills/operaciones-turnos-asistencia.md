---
name: operaciones-turnos-asistencia
description: "Publica horarios y controla las marcas de entrada y salida."
scope: baseline
agent: operaciones
version: v0.2.0
process_key: extension.operaciones_turnos
catalog_area: extension
params: [biometrico]
sources:
  - "GUIA 1.6.8, 2.2 paso 18"
  - "ESQ erp_10 (hr.schedule_shift)"
---

# operaciones-turnos-asistencia

Publica horarios y controla las marcas de entrada y salida.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{biometrico}`

## Pasos

1. Definir plantillas de turno (`hr.shift_templates`) y programar turnos (`hr.schedule_shift`).
2. Publicar los horarios al personal.
3. Registrar marcas (`hr.attendance_punches`) desde {biometrico} o el medio que defina el cliente.

## Pendientes

- PENDIENTE: Medio de marcaje sin biométrico.

## Fuentes

- GUIA 1.6.8, 2.2 paso 18
- ESQ erp_10 (hr.schedule_shift)
