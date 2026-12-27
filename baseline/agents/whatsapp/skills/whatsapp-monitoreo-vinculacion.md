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

1. Revisar el estado de la conexión del {gateway_whatsapp} con `GET /instance/connectionState/$EVOLUTION_INSTANCE_NAME` en `EVOLUTION_API_URL` y la cabecera `apikey` tomada de `EVOLUTION_INSTANCE_TOKEN`, sin mostrar esos valores.
2. Si se desvincula, poner el conector en `needs_human` (`whatsapp_unlinked_401`) y avisar al operador y al dueño. Al dueño se le dice en lenguaje sencillo que su WhatsApp se desconectó y que necesita volver a vincularlo.
3. Al volver la conexión, recuperar del historial de la misma instancia los mensajes que no se entregaron y reenviarlos.

## Reglas

- Usar solo `EVOLUTION_API_URL`, `EVOLUTION_INSTANCE_NAME` y `EVOLUTION_INSTANCE_TOKEN`, guardadas como `env_secret` en la bóveda del cliente. El bot del cliente se conecta **únicamente** a `EVOLUTION_INSTANCE_NAME` usando `EVOLUTION_INSTANCE_TOKEN`. Nunca pide ni guarda la clave global de Evolution API, y nunca lista, crea, elimina ni accede a otras instancias del servidor compartido de Evolution API. Al cliente se le habla siempre en español sencillo, sin términos técnicos, y nunca se imprimen ni se exponen los valores de estas variables en chats, logs, archivos, memorias o respaldos.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.2 punto 2, RF-14, RNF-07
- GUIA 1.6.2, 3.5
- CONV-WhatsApp
