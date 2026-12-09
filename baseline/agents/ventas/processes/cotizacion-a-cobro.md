# De cotización a cobro

- **Agente dueño:** Ventas (`ventas`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `ventas-cotizacion-orden`, `ventas-embudo-crm`

## Disparador

Un prospecto o cliente pide cotización.

## Entradas

- Datos del cliente
- Productos o servicios

## Pasos

1. Cotización.
2. Orden de venta y calendario de cobros.
3. Cobros.

## Salidas

- Orden de venta y cobros registrados

## Tablas

- `crm.quotes`
- `crm.quote_lines`
- `crm.sales_orders`
- `crm.payment_schedules`
- `crm.customer_payments`

## A quién entrega

- Proyectos: orden de venta para ejecutar
- Finanzas: cobros contabilizados

## Escalación

- Descuento → aprobación `crm_quote_discount`.
- Cobro vencido → `crm.refresh_overdue` y aviso.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k
- ESQ erp_11
