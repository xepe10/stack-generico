---
name: proyectos-ejecucion-evento
description: "Ejecuta un evento o proyecto confirmado: personal, costos directos y pago al personal."
scope: baseline
agent: proyectos
version: v0.2.0
process_key: extension.proyectos_ejecucion
catalog_area: extension
sources:
  - "REQ 4.k"
  - "GUIA 1.6.10"
  - "ESQ erp_11_crm.sql, erp_01 (crm_staff_payout)"
---

# proyectos-ejecucion-evento

Ejecuta un evento o proyecto confirmado: personal, costos directos y pago al personal.

## Pasos

1. Crear la ejecución desde la orden de venta (`crm.create_engagement`) y, si es un evento en el local, sincronizar `pos.events` (`crm.sync_pos_event`).
2. Asignar personal (`crm.engagement_staff`, `pos.event_staff`).
3. Registrar costos directos (`crm.engagement_expenses`); cada costo solo se liga a un DTE recibido y vigente; contabilizar con `crm.post_engagement_expense`.
4. Pagar al personal del evento con aprobación `crm_staff_payout` (`crm.pay_staff_assignment`, `crm.post_staff_payout`).
5. Al terminar, reconocer el ingreso (`crm.recognize_revenue`).

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k
- GUIA 1.6.10
- ESQ erp_11_crm.sql, erp_01 (crm_staff_payout)
