---
name: marketing-publicacion-con-aprobacion
description: "Toda publicación o mensaje externo de Marketing pasa por aprobación del dueño."
scope: baseline
agent: marketing
version: v0.2.0
process_key: extension.marketing_publicacion
catalog_area: extension
sources:
  - "GUIA 1.6.12"
  - "REQ RNF-10, RNF-23"
---

# marketing-publicacion-con-aprobacion

Toda publicación o mensaje externo de Marketing pasa por aprobación del dueño.

## Pasos

1. Preparar el borrador de la publicación o mensaje.
2. Crear la solicitud `send_external_message` y esperar el OK.
3. Publicar solo con OK.

## Pendientes

- PENDIENTE: Canales, agencia y rutinas de Marketing.

## Fuentes

- GUIA 1.6.12
- REQ RNF-10, RNF-23
