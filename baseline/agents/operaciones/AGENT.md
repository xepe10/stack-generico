# Operaciones

- **Slug:** `operaciones`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Operaciones
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 3 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Turnos, horarios y asistencia; apertura y cierre del servicio; coordinación del piso (salones, mesas y comandas). Es un agente separado de RRHH (decidido 7/12/2026).

## Alcance

- Plantillas de turno, horarios y marcas de asistencia [Anexo A].
- Piso del POS: salones, mesas y comandas de cocina [Anexo A].
- Apertura y cierre del servicio [REQ 4.k].

## Tablas que posee (escritura) — 7

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `pos.dining_areas` (decidido)
- `pos.tables` (decidido)
- `pos.kitchen_tickets` (decidido)
- `pos.kitchen_ticket_lines` (decidido)
- `hr.attendance_punches` (decidido)
- `hr.shift_schedules` (decidido)
- `hr.shift_templates` (decidido)

## Tablas que lee — 2

- `hr.departments` (propuesto)
- `hr.job_positions` (propuesto)

Lecturas que la GUIA 1.6.8 agrega y que el Anexo A no lista: `hr.employees`. PENDIENTE: agregarlas al Anexo A.

Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {biometrico} o marcaje, si el cliente lo tiene [GUIA 1.6.8].
- WhatsApp para coordinar el piso [GUIA 1.6.8].

## Rutinas

- Publicación de horarios, control de marcas y checklist de apertura y cierre; el contenido del checklist es PENDIENTE con cada cliente [GUIA 1.6.8].

## Criterio de «listo»

Empleados y organigrama disponibles; plantillas de turno definidas [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Pasos 10 y 18 (biométrico) [GUIA 2.2].

## Skills genéricos

- [`operaciones-turnos-asistencia`](skills/operaciones-turnos-asistencia.md) — Publica horarios y controla las marcas de entrada y salida.
- [`operaciones-apertura-cierre-servicio`](skills/operaciones-apertura-cierre-servicio.md) — Checklist de apertura y cierre del servicio.

## Procesos

- [`turnos-y-asistencia`](processes/turnos-y-asistencia.md) — Turnos y asistencia

## Interacciones

- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)

## Pendientes

- PENDIENTE: Contenido del checklist de apertura y cierre del servicio [GUIA 1.6.8].
- PENDIENTE: Cómo se registra la asistencia sin biométrico (WhatsApp o Excel) [GUIA 2.2 paso 18].
- PENDIENTE: Integrantes del grupo de WhatsApp de Operaciones (propuesto en la oferta, sin confirmar).

## Fuentes

- REQ 4.k (decisión 7/12/2026), Anexo A
- GUIA 1.6.8, 2.2, 3.3
- OFERTA (grupo Operaciones / Personal)
