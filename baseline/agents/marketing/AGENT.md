# Marketing

- **Slug:** `marketing`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Marketing
- **`agent_kind` en `platform.tenant_agents`:** `module (o public si da la cara al público)`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 5 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Campañas, redes sociales, promociones y el trabajo con la agencia externa. No tiene tablas en la línea base.

## Alcance

- Campañas, redes sociales, promociones y agencia externa (propuesto) [REQ 4.k].

## Tablas que posee (escritura) — 0

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- Ninguna en la línea base.

## Tablas que lee — 0

- Ninguna asignada explícitamente en el Anexo A.

Lecturas que la GUIA 1.6.12 agrega y que el Anexo A no lista: `core.customers`. PENDIENTE: agregarlas al Anexo A.

Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Redes sociales y agencia — PENDIENTE [GUIA 1.6.12].
- Si actúa de cara al público, se aprovisiona como agente `public`, sin acceso a caja, bancos, facturación ni credenciales (RNF-23) [GUIA 1.6.12].

## Rutinas

- PENDIENTE. Toda publicación o mensaje externo requiere aprobación `send_external_message` [GUIA 1.6.12].

## Criterio de «listo»

Alcance, conexiones y tablas propias definidas con el cliente — PENDIENTE [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 18 (redes sociales y agencia) [GUIA 2.2].

## Skills genéricos

- [`marketing-publicacion-con-aprobacion`](skills/marketing-publicacion-con-aprobacion.md) — Toda publicación o mensaje externo de Marketing pasa por aprobación del dueño.

## Procesos

- PENDIENTE: no hay procesos respaldados por las fuentes para este agente.

## Interacciones

- Ver `baseline/interactions/matrix.md`.

## Pendientes

- PENDIENTE: Tablas, conexiones, rutinas y procesos de Marketing [GUIA 4.3 #16].
- PENDIENTE: Si es `module` o `public` [GUIA 1.6.12].

## Fuentes

- REQ 4.k
- GUIA 1.6.12, 2.2 paso 18, 3.3
