# Ventas

- **Slug:** `ventas`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Ventas y CRM
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 4 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Ventas por canal, ticket promedio, metas y mezcla de productos. Es dueño explícito del CRM comercial: prospectos, clientes, embudo, seguimiento, cotizaciones, contratos comerciales y cobros.

## Alcance

- CRM comercial: prospectos, embudos, oportunidades, actividades [REQ 4.k; Anexo A].
- Cotizaciones, órdenes de venta, calendario de cobros y cobros de clientes [Anexo A].
- Clientes (`core.customers`, propuesto) [Anexo A].
- Seguimiento de ventas por canal, ticket promedio, metas y mezcla [REQ 4.k].

## Tablas que posee (escritura) — 14

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `core.customers` (propuesto)
- `crm.activities` (decidido)
- `crm.customer_contacts` (decidido)
- `crm.customer_payments` (decidido)
- `crm.customer_types` (decidido)
- `crm.deal_stage_history` (decidido)
- `crm.deals` (decidido)
- `crm.leads` (decidido)
- `crm.payment_schedules` (decidido)
- `crm.pipeline_stages` (decidido)
- `crm.pipelines` (decidido)
- `crm.quote_lines` (decidido)
- `crm.quotes` (decidido)
- `crm.sales_orders` (decidido)

## Tablas que lee — 3

- `crm.engagement_expenses` (propuesto)
- `crm.engagement_staff` (propuesto)
- `crm.engagements` (propuesto)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {canal_prospectos}: correo o formulario de prospectos — PENDIENTE [GUIA 1.6.9].
- WhatsApp [GUIA 1.6.9].

## Rutinas

- Seguimiento del embudo; vencimiento de cotizaciones (`crm.expire_quotes`) y cobros vencidos (`crm.refresh_overdue`) [GUIA 1.6.9; ESQ erp_11].

## Criterio de «listo»

Reglas de contabilización del CRM sembradas; clientes cargados si el cliente los tiene [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 16 (clientes, CRM y eventos) [GUIA 2.2].

## Skills genéricos

- [`ventas-embudo-crm`](skills/ventas-embudo-crm.md) — Mantiene el embudo comercial: prospectos, oportunidades, actividades y vencimientos.
- [`ventas-cotizacion-orden`](skills/ventas-cotizacion-orden.md) — De cotización a orden de venta, calendario de cobros y registro de cobros.

## Procesos

- [`cotizacion-a-cobro`](processes/cotizacion-a-cobro.md) — De cotización a cobro

## Interacciones

- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)

## Pendientes

- PENDIENTE: Frecuencia del seguimiento del embudo y de cobros vencidos (no hay horario en las fuentes).
- PENDIENTE: Canal de entrada de prospectos [GUIA 1.6.9].
- PENDIENTE: Metas de venta: no hay tabla de metas en la línea base; si se necesitan, Ventas crea la tabla en la base del cliente [REQ 4.k punto 6].
- PENDIENTE: Confirmar `core.customers` en Ventas (propuesto, decisión 19).

## Fuentes

- REQ 4.k, Anexo A
- GUIA 1.6.9, 2.2 paso 16, 3.3
- ESQ erp_11_crm.sql
