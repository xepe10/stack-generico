# Ruteo de evidencias de cierre

- **Agente dueño:** WhatsApp / mensajería (soporte transversal) (`whatsapp`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `whatsapp-ruteo-mensajes`

## Disparador

Llega un mensaje al grupo de caja.

## Entradas

- Mensaje y media del grupo

## Pasos

1. Guardar media.
2. Aplicar regla de ruteo.
3. Reenviar crudo al agente destino, usando solo la instancia `EVOLUTION_INSTANCE_NAME` del cliente.
4. Registrar el id reenviado.

## Salidas

- Evidencia entregada a Caja

## Tablas

- core.attachments (propuesta)
- `platform.raw_ingestions`

## A quién entrega

- Caja/POS

## Escalación

- Grupo que deja de entregar → avisar al dueño.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k
- PERFIL-WhatsApp
- CONV-WhatsApp
