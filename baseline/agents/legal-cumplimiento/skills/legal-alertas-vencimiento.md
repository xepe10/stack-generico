---
name: legal-alertas-vencimiento
description: "Genera alertas antes del vencimiento y registra las renovaciones."
scope: baseline
agent: legal-cumplimiento
version: v0.2.0
process_key: extension.legal_alertas
catalog_area: extension
sources:
  - "REQ RF-34"
  - "GUIA 1.6.11"
---

# legal-alertas-vencimiento

Genera alertas antes del vencimiento y registra las renovaciones.

## Pasos

1. Crear en `legal.document_renewals` la alerta con `alert_on` y `due_on` para cada documento.
2. En la fecha de alerta, avisar al responsable y al dueño.
3. Al renovarse, registrar `renewed_expires_on` y el nuevo archivo.

## Pendientes

- PENDIENTE: Anticipación de la alerta.
- PENDIENTE: Grupo de WhatsApp de destino.

## Fuentes

- REQ RF-34
- GUIA 1.6.11
