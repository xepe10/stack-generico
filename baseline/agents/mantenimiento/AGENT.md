# Mantenimiento

- **Slug:** `mantenimiento`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Mantenimiento
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 5 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Equipos e instalaciones, mantenimiento preventivo y reparaciones. No tiene tablas en la línea base; los equipos que son activos fijos viven en `acct.fixed_assets` (de Finanzas y Contabilidad).

## Alcance

- Equipos e instalaciones, mantenimiento preventivo y reparaciones (propuesto) [REQ 4.k].

## Tablas que posee (escritura) — 0

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- Ninguna en la línea base.

## Tablas que lee — 0

- Ninguna asignada explícitamente en el Anexo A.

Lecturas que la GUIA 1.6.13 agrega y que el Anexo A no lista: `acct.fixed_assets`, `core.suppliers`. PENDIENTE: agregarlas al Anexo A.

Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Proveedores de servicio (`core.suppliers`, solo lectura) — PENDIENTE [GUIA 1.6.13].

## Rutinas

- Recordatorios de mantenimiento preventivo — PENDIENTE [GUIA 1.6.13].

## Criterio de «listo»

Alcance, conexiones y tablas propias definidas con el cliente — PENDIENTE [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 18 (equipos e instalaciones) [GUIA 2.2].

## Skills genéricos

- [`mantenimiento-registro-equipos`](skills/mantenimiento-registro-equipos.md) — Registra los equipos e instalaciones del cliente y la frecuencia de mantenimiento que indique.

## Procesos

- PENDIENTE: no hay procesos respaldados por las fuentes para este agente.

## Interacciones

- Ver `baseline/interactions/matrix.md`.

## Pendientes

- PENDIENTE: Tablas propias (por ejemplo un plan preventivo) y su registro en la matriz [GUIA 1.6.13].
- PENDIENTE: Rutinas y procesos de Mantenimiento [GUIA 4.3 #16].

## Fuentes

- REQ 4.k
- GUIA 1.6.13, 2.2 paso 18
