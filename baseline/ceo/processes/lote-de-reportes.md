# Solicitud y reenvío del lote de reportes

- **Agente dueño:** CEO (orquestador) (`ceo`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `ceo-solicitar-lote-reportes`, `analitica-lote-periodico`

## Disparador

Día y hora del lote en `platform.tenant_configs`.

## Entradas

- Periodo del lote

## Pasos

1. Pedir a Analítica las cifras por día (venta total; licor al costo) y los faltantes.
2. Recibir la respuesta.
3. Reenviar al dueño.

## Salidas

- Lote en el chat o grupo del dueño

## Tablas

- analytics.* (lectura por Analítica)

## A quién entrega

- Analítica
- Dueño

## Escalación

- Dato faltante → se entrega marcado como FALTA.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.1, 4.k
- CONV-Analitica
