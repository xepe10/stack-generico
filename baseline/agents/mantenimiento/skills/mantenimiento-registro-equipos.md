---
name: mantenimiento-registro-equipos
description: "Registra los equipos e instalaciones del cliente y la frecuencia de mantenimiento que indique."
scope: baseline
agent: mantenimiento
version: v0.2.0
process_key: extension.mantenimiento_equipos
catalog_area: extension
sources:
  - "GUIA 1.6.13, 2.2 paso 18"
  - "REQ 4.k punto 6"
---

# mantenimiento-registro-equipos

Registra los equipos e instalaciones del cliente y la frecuencia de mantenimiento que indique.

## Pasos

1. Pedir la lista de equipos importantes y cada cuánto se les da mantenimiento (paso 18).
2. Si son activos fijos, leerlos de `acct.fixed_assets`.
3. Guardar el plan en una tabla propia del cliente y registrarla en su matriz.

## Pendientes

- PENDIENTE: Tabla del plan preventivo (no existe en la línea base).
- PENDIENTE: Recordatorios.

## Fuentes

- GUIA 1.6.13, 2.2 paso 18
- REQ 4.k punto 6
