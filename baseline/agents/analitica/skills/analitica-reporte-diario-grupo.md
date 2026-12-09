---
name: analitica-reporte-diario-grupo
description: "PROPUESTA: reporte diario automático en el grupo de reportes con venta del día, costo de insumos y % de uso del licor."
scope: baseline
agent: analitica
version: v0.2.0
process_key: analitica.reporte_diario
catalog_area: analitica
status: propuesta
sources:
  - "OFERTA (resultado «Sus números del día»)"
---

# analitica-reporte-diario-grupo

PROPUESTA: reporte diario automático en el grupo de reportes con venta del día, costo de insumos y % de uso del licor.

> **Propuesta.** Este skill sale de la oferta comercial y no corre hoy en un cliente de referencia. No se activa hasta que el dueño lo confirme.

## Pasos

1. Tomar la venta del día anterior, el costo de insumos y el consumo de licor.
2. Publicar en el grupo de Reportes / Gerencia.

## Pendientes

- PENDIENTE: Es una promesa de la oferta comercial; en un cliente de referencia hoy corre como lotes dos veces por semana.
- PENDIENTE: Fórmulas de «costo de insumos» y «% de utilización del licor».
- PENDIENTE: Grupo y hora de publicación por cliente.

## Fuentes

- OFERTA (resultado «Sus números del día»)
