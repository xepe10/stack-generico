# Proyectos (etiqueta «Eventos» en bares)

- **Slug:** `proyectos`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Proyectos
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 4 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Trabajos con plazo y entregables: ejecución de eventos y proyectos, personal y costos de cada trabajo, y seguimiento de pendientes. Cada cliente le pone la etiqueta de su giro; en un bar se llama «Eventos». Eventos NO es un agente aparte (decidido 8/12/2026).

## Alcance

- Eventos privados (`pos.events`, `pos.event_staff`) [Anexo A].
- Ejecución del evento o proyecto: personal y costos directos (`crm.engagements` y relacionadas) [Anexo A].
- Lee cotizaciones, órdenes de venta, calendario de cobros y cobros de Ventas [REQ 4.k notas].

## Tablas que posee (escritura) — 5

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `pos.events` (propuesto)
- `pos.event_staff` (propuesto)
- `crm.engagement_expenses` (propuesto)
- `crm.engagement_staff` (propuesto)
- `crm.engagements` (propuesto)

## Tablas que lee — 5

- `crm.customer_payments` (decidido)
- `crm.payment_schedules` (decidido)
- `crm.quote_lines` (decidido)
- `crm.quotes` (decidido)
- `crm.sales_orders` (decidido)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Ninguna propia; calendario o agenda de eventos — PENDIENTE [GUIA 1.6.10].

## Rutinas

- Seguimiento de cada evento confirmado; registro de costos directos (un costo solo se liga a un DTE recibido y vigente) y pago al personal del evento, con reglas de contabilización del CRM [GUIA 1.6.10].

## Criterio de «listo»

Ventas activo y empleados cargados [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 16 [GUIA 2.2].

## Skills genéricos

- [`proyectos-ejecucion-evento`](skills/proyectos-ejecucion-evento.md) — Ejecuta un evento o proyecto confirmado: personal, costos directos y pago al personal.

## Procesos

- [`ejecucion-de-evento`](processes/ejecucion-de-evento.md) — Ejecución de evento o proyecto

## Interacciones

- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)

## Pendientes

- PENDIENTE: Si algún cliente necesita Eventos separado de Proyectos [GUIA 4.3 #17]. Para la línea base está decidido que van juntos (MEM 8/12).
- PENDIENTE: Calendario o agenda de eventos [GUIA 1.6.10].
- PENDIENTE: Cómo pide Proyectos insumos a Compras y personal a Operaciones/RRHH (no hay proceso en las fuentes; ver flujo eventos-proyectos).

## Fuentes

- REQ 4.k (fusión 7/12/2026), Anexo A
- GUIA 1.6.10, 2.2 paso 16, 3.3
- MEM 8/12
- OFERTA
- ESQ erp_11_crm.sql
