# Ejecución de evento o proyecto

- **Agente dueño:** Proyectos (etiqueta «Eventos» en bares) (`proyectos`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `proyectos-ejecucion-evento`

## Disparador

Orden de venta confirmada de un evento o proyecto.

## Entradas

- Orden de venta
- Personal
- Costos

## Pasos

1. Crear ejecución.
2. Asignar personal.
3. Registrar costos ligados a DTE.
4. Pagar personal con aprobación.
5. Reconocer ingreso.

## Salidas

- Evento ejecutado y costeado

## Tablas

- `crm.engagements`
- `crm.engagement_staff`
- `crm.engagement_expenses`
- `pos.events`
- `pos.event_staff`

## A quién entrega

- Ventas: avance
- Finanzas: costos e ingreso contabilizados

## Escalación

- Costo sin DTE vigente → no se liga.
- Pago al personal → aprobación `crm_staff_payout`.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k
- GUIA 1.6.10
- ESQ erp_11
