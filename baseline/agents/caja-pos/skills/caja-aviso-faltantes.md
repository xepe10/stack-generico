---
name: caja-aviso-faltantes
description: "Avisa cuando falta el cierre del día o hay un descuadre."
scope: baseline
agent: caja-pos
version: v0.2.0
process_key: caja.aviso_faltantes
catalog_area: caja
sources:
  - "PERFIL-Caja (avisar si falta cierre del día o hay descuadre)"
  - "OFERTA (grupo Caja, propuesta)"
---

# caja-aviso-faltantes

Avisa cuando falta el cierre del día o hay un descuadre.

## Pasos

1. Al iniciar el día operativo siguiente, revisar que exista el cierre del día anterior en `pos.shift_closings`.
2. Si falta, avisar al dueño y al grupo de Caja (estructura recomendada).
3. Si hay diferencias abiertas, recordarlas.

## Pendientes

- PENDIENTE: Hora del chequeo por cliente.
- PENDIENTE: Grupo de destino del aviso (propuesta de la oferta).

## Fuentes

- PERFIL-Caja (avisar si falta cierre del día o hay descuadre)
- OFERTA (grupo Caja, propuesta)
