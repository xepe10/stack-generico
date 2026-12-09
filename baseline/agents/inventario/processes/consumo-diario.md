# Consumo diario al costo

- **Agente dueño:** Inventario (`inventario`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `inventario-consumo-diario`, `inventario-calidad-maestros`

## Disparador

Rutina diaria del cliente (después de que el equipo carga ajustes o conteos).

## Entradas

- Kardex del {sistema_inventario}
- Regla de `platform.date_attribution_rules`

## Pasos

1. Aplicar la regla de fecha.
2. Extraer consumos.
3. Calcular costo.
4. Si sale vacío y aplica `carry_forward_empty`, decir que pasa al siguiente conteo.
5. Guardar y entregar a Analítica.

## Salidas

- Consumo al costo por día de negocio

## Tablas

- `inv.movements`
- `inv.daily_consumption`
- `inv.counts`

## A quién entrega

- Analítica: consumo al costo por familia

## Escalación

- Sesión del sistema caducada → `needs_human` (`session_expired`) y pedir login al dueño.
- Ajustes positivos sospechosos → preguntar al dueño.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ RF-09, RF-10, 2.2
- CONV-Inventario
