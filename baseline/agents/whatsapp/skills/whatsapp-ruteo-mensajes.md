---
name: whatsapp-ruteo-mensajes
description: "Recibe mensajes de los grupos y los reenvía crudos al agente destino según reglas de ruteo."
scope: baseline
agent: whatsapp
version: v0.2.0
process_key: mensajeria.ruteo
catalog_area: mensajeria
params: [gateway_whatsapp, rutas]
sources:
  - "PERFIL-WhatsApp"
  - "CONV-WhatsApp"
  - "REQ 4.k (WhatsApp → Caja)"
---

# whatsapp-ruteo-mensajes

Recibe mensajes de los grupos y los reenvía crudos al agente destino según reglas de ruteo.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{gateway_whatsapp}`
- `{rutas}`

## Pasos

1. Recibir el mensaje por webhook del {gateway_whatsapp}.
2. Buscar la regla de ruteo del grupo (`client.yaml` → `whatsapp.rutas`).
3. Reenviar al agente destino el mensaje crudo: id, hora GT, remitente, texto y media guardada.
4. Indicar al destino lo que la regla prohíbe (por ejemplo «no interpretes totales»).

## Reglas

- No interpreta cierres ni registra en tesorería.
- No responde en masa a grupos sin regla explícita.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- PERFIL-WhatsApp
- CONV-WhatsApp
- REQ 4.k (WhatsApp → Caja)
