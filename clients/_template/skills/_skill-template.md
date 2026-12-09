---
name: <cliente>-<sistema>-<tarea>          # p. ej. acme-pos-cierre-foto
description: <qué hace, en una línea, con el sistema concreto del cliente>
scope: client
client: <cliente>
agent: <slug del agente de baseline>
extends: <skill genérico de baseline>     # obligatorio salvo que sea un proceso privado nuevo (extends: none)
mode: extend                               # extend = agrega pasos al genérico; override = reemplaza pasos concretos
overrides: []                              # solo con mode: override → números de paso del genérico que reemplaza
version: v0.1.0
process_key: <cliente>-<sistema>-<tarea>
catalog_area: <área de platform.process_catalog>
sources:
  - "<respuesta del onboarding, conversación o documento que lo respalda>"
---
# <cliente>-<sistema>-<tarea>

<Descripción. Qué agrega sobre el genérico.>

## Pasos

1. <paso concreto del sistema del cliente>

## Reglas

- <regla propia del cliente>

## Pendientes

- PENDIENTE: <lo que falte decidir con el cliente>

## Fuentes

- <fuente>
