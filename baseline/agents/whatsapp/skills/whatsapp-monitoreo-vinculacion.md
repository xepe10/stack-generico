---
name: whatsapp-monitoreo-vinculacion
description: "Vigila la vinculación del número y avisa cuando hace falta intervención humana."
scope: baseline
agent: whatsapp
version: v0.2.0
process_key: mensajeria.vinculacion
catalog_area: mensajeria
params: [gateway_whatsapp]
sources:
  - "REQ 2.2 punto 2, RF-14, RNF-07"
  - "GUIA 1.6.2, 3.5"
  - "CONV-WhatsApp"
---

# whatsapp-monitoreo-vinculacion

Vigila la vinculación del número y avisa cuando hace falta intervención humana.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{gateway_whatsapp}`

## Pasos

1. Revisar el estado de la conexión del {gateway_whatsapp}.
2. Si se desvincula, poner el conector en `needs_human` (`whatsapp_unlinked_401`) y avisar al operador y al dueño.
3. Al volver la conexión, recuperar del historial los mensajes que no se entregaron y reenviarlos.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.2 punto 2, RF-14, RNF-07
- GUIA 1.6.2, 3.5
- CONV-WhatsApp
