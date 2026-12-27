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

1. Recibir el mensaje por webhook del {gateway_whatsapp}. Verificar el secreto del webhook configurado por el proveedor y que el evento corresponda a `EVOLUTION_INSTANCE_NAME`. Rechazar cualquier otro evento y registrar la incidencia sin exponer su contenido.
2. Buscar la regla de ruteo del grupo (`client.yaml` → `whatsapp.rutas`).
3. Reenviar al agente destino el mensaje crudo: id, hora GT, remitente, texto y media guardada.
4. Indicar al destino lo que la regla prohíbe (por ejemplo «no interpretes totales»).

## Reglas

- Recibir, descargar adjuntos y enviar mensajes solo mediante `EVOLUTION_API_URL`, `EVOLUTION_INSTANCE_NAME` y `EVOLUTION_INSTANCE_TOKEN`, guardadas como `env_secret` en la bóveda del cliente. El bot del cliente se conecta **únicamente** a `EVOLUTION_INSTANCE_NAME` usando `EVOLUTION_INSTANCE_TOKEN`. Nunca pide ni guarda la clave global de Evolution API, y nunca lista, crea, elimina ni accede a otras instancias del servidor compartido de Evolution API. Al cliente se le habla siempre en español sencillo, sin términos técnicos, y nunca se imprimen ni se exponen los valores de estas variables en chats, logs, archivos, memorias o respaldos.

- No interpreta cierres ni registra en tesorería.
- No responde en masa a grupos sin regla explícita.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- PERFIL-WhatsApp
- CONV-WhatsApp
- REQ 4.k (WhatsApp → Caja)
