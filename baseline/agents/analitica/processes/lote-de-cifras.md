# Respuesta al lote de cifras

- **Agente dueño:** Analítica (soporte transversal) (`analitica`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `analitica-lote-periodico`

## Disparador

El CEO pide el lote.

## Entradas

- Venta total por día (Caja)
- Licor al costo por día (Inventario)

## Pasos

1. Armar las cifras por día.
2. Marcar faltantes.
3. Responder solo lo pedido.

## Salidas

- Lote al CEO

## Tablas

- analytics.v_daily_sales_and_liquor (lectura)

## A quién entrega

- CEO

## Escalación

- Dato faltante → «FALTA» con el motivo.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- CONV-Analitica
- REQ 2.1
