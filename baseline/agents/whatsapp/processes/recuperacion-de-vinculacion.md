# Recuperación de la vinculación

- **Agente dueño:** WhatsApp / mensajería (soporte transversal) (`whatsapp`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `whatsapp-monitoreo-vinculacion`

## Disparador

El servicio de Evolution API se cae o el número se desvincula.

## Entradas

- Estado del conector

## Pasos

1. Revisar únicamente el estado de `EVOLUTION_INSTANCE_NAME` en `EVOLUTION_API_URL`, con `EVOLUTION_INSTANCE_TOKEN`.
2. Si el servicio no responde o la instancia no existe, avisar al administrador del proveedor. Solo ese administrador restablece el servicio o recrea la instancia. El bot del cliente se conecta **únicamente** a `EVOLUTION_INSTANCE_NAME` usando `EVOLUTION_INSTANCE_TOKEN`. Nunca pide ni guarda la clave global de Evolution API, y nunca lista, crea, elimina ni accede a otras instancias del servidor compartido de Evolution API.
3. Pedir al dueño, en lenguaje sencillo, que vuelva a vincular su WhatsApp.
4. Recuperar y reenviar lo no entregado, únicamente de la instancia del cliente.

## Salidas

- Conector `active` y mensajes recuperados

## Tablas

- `platform.connectors`

## A quién entrega

- Caja y demás destinos de ruteo

## Escalación

- Desvinculado → `needs_human` (`whatsapp_unlinked_401`), aviso al operador y al dueño.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.2, RF-14, RNF-07
- CONV-WhatsApp
