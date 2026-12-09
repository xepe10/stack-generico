# Recepción de pedido y carga a inventario

- **Agente dueño:** Inventario (`inventario`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `inventario-recepcion-compra`

## Disparador

El proveedor entrega una orden `ordered`.

## Entradas

- Orden y líneas de Compras
- Mercadería recibida

## Pasos

1. Validar contra la orden.
2. Actualizar `received_date` y `status = received`.
3. Cargar movimientos `purchase`.
4. Reportar diferencias a Compras.

## Salidas

- Inventario actualizado

## Tablas

- inv.purchases (solo recepción)
- `inv.movements`

## A quién entrega

- Compras: diferencias de recepción
- Facturación/Finanzas: la compra queda lista para su DTE y cuenta por pagar

## Escalación

- Diferencia de cantidades o productos → Compras y dueño.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k (decisión 8/12/2026)
- GUIA 1.6.4
