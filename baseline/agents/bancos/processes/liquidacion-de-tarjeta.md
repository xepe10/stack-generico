# Liquidación de lotes de tarjeta

- **Agente dueño:** Bancos (soporte de Finanzas y Contabilidad) (`bancos`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `bancos-liquidaciones-tarjeta`

## Disparador

Caja pide la LIQ de los lotes de un cierre.

## Entradas

- Lotes del cierre (lote, terminal, bruto)

## Pasos

1. Buscar LIQ del día operativo.
2. Cruzar por monto.
3. Calcular retención.
4. Pedir OK al dueño.
5. Entregar a Caja.

## Salidas

- LIQ conciliadas por lote

## Tablas

- `bank.card_settlements`

## A quién entrega

- Caja: referencia, neto y retención por lote

## Escalación

- Retención fuera de lo normal → dueño.
- LIQ que no aparece → reintentar al día siguiente y avisar.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.1, RF-07
- CONV-Bancos
- CONV-Caja
