# Recuperación de la vinculación

- **Agente dueño:** WhatsApp / mensajería (soporte transversal) (`whatsapp`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `whatsapp-monitoreo-vinculacion`

## Disparador

El gateway se cae o el número se desvincula.

## Entradas

- Estado del conector

## Pasos

1. Levantar el gateway.
2. Recrear la instancia si hace falta.
3. Pedir al dueño que revincule.
4. Recuperar y reenviar lo no entregado.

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
