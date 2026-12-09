# Ciclo de la orden de compra

- **Agente dueño:** Compras (`compras`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `compras-propuesta-pedido`, `compras-orden-de-compra`

## Disparador

Alerta de mínimos de Inventario o revisión periódica de niveles.

## Entradas

- Niveles y mínimos
- Proveedor por defecto

## Pasos

1. Propuesta de pedido.
2. OK del dueño.
3. Orden `draft` → `ordered`.
4. Envío al proveedor con aprobación.
5. Seguimiento hasta la recepción por Inventario.

## Salidas

- Orden enviada al proveedor

## Tablas

- `inv.purchases`
- `inv.purchase_lines`
- `core.suppliers`

## A quién entrega

- Inventario: orden pendiente de recibir
- Proveedor: la orden

## Escalación

- Sin OK del dueño → la orden queda en `draft`.

## Pendientes

- PENDIENTE: Canal de envío a proveedores.
- PENDIENTE: Presupuesto de compra (sin tabla).

## Fuentes

- REQ 4.k
- GUIA 1.6.5
- PERFIL-Inventario
