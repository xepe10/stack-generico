# WhatsApp / mensajería (soporte transversal)

- **Slug:** `whatsapp`
- **Tipo:** Agente de soporte (línea base)
- **Área según la 4.k:** Transversal: canal de mensajería
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `mensajeria`
- **Ola de activación:** 0 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Centro de mensajería: mantiene la conexión del número del negocio, recibe los mensajes de los grupos y los reparte a los agentes especializados según reglas. No interpreta cierres ni registra en tesorería.

## Alcance

- Recibir fotos y mensajes de corte del personal y pasarlos a Caja/POS [REQ 4.k].
- Clasificar y reenviar contenido según reglas de ruteo [PERFIL-WhatsApp].
- Avisar si la sesión cae o un grupo deja de entregar (RF-14) [PERFIL-WhatsApp].
- `core.attachments` para las fotos de corte (propuesta) [Anexo A].

## Tablas que posee (escritura) — 1

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `core.attachments` (propuesta)

## Tablas que lee — 1

- `platform.raw_ingestions` (sistema)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {gateway_whatsapp}: puede ser un gateway autoalojado no oficial (vinculación de dispositivo) o la API oficial de WhatsApp Business; elegir es la decisión 3 [GUIA 1.6.2].

## Rutinas

- Monitoreo de la vinculación; alerta si se desvincula (`needs_human_reason = whatsapp_unlinked_401`) [GUIA 1.6.2].

## Criterio de «listo»

Conector `messaging` en estado `active` y una prueba de mensaje recibida y respondida [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 5 [GUIA 2.2].

## Skills genéricos

- [`whatsapp-ruteo-mensajes`](skills/whatsapp-ruteo-mensajes.md) — Recibe mensajes de los grupos y los reenvía crudos al agente destino según reglas de ruteo.
- [`whatsapp-monitoreo-vinculacion`](skills/whatsapp-monitoreo-vinculacion.md) — Vigila la vinculación del número y avisa cuando hace falta intervención humana.

## Procesos

- [`ruteo-de-evidencias`](processes/ruteo-de-evidencias.md) — Ruteo de evidencias de cierre
- [`recuperacion-de-vinculacion`](processes/recuperacion-de-vinculacion.md) — Recuperación de la vinculación

## Interacciones

- [Reportería: todos → Analítica → grupo de WhatsApp](../../interactions/flows/reporteria.md)

## Pendientes

- PENDIENTE: Gateway definitivo y hosting persistente (decisiones 2 y 3) [GUIA 1.6.2].
- PENDIENTE: Reglas de ruteo hacia Inventario, Bancos y otros, «cuando el dueño las defina» [PERFIL-WhatsApp].
- PENDIENTE: Confirmar `core.attachments` en WhatsApp (propuesta, decisión 19).

## Fuentes

- REQ 2.1, 2.2, 4.k, Anexo A, RF-14, RNF-07
- GUIA 1.6.2, 2.2 paso 5, 3.3
- PERFIL-WhatsApp
- CONV-WhatsApp
- SCRIPT clients/<cliente>/scripts/<script-de-recuperacion>
