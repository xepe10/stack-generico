---
name: ventas-embudo-crm
description: "Mantiene el embudo comercial: prospectos, oportunidades, actividades y vencimientos."
scope: baseline
agent: ventas
version: v0.2.0
process_key: extension.ventas_embudo
catalog_area: extension
sources:
  - "REQ 4.k"
  - "GUIA 1.6.9"
  - "ESQ erp_11_crm.sql"
---

# ventas-embudo-crm

Mantiene el embudo comercial: prospectos, oportunidades, actividades y vencimientos.

## Pasos

1. Registrar prospectos (`crm.leads`) y convertirlos (`crm.convert_lead`).
2. Mover oportunidades por etapas (`crm.deals`, `crm.deal_stage_history`).
3. Vencer cotizaciones (`crm.expire_quotes`) y marcar cobros vencidos (`crm.refresh_overdue`).

## Pendientes

- PENDIENTE: Frecuencia.

## Fuentes

- REQ 4.k
- GUIA 1.6.9
- ESQ erp_11_crm.sql
