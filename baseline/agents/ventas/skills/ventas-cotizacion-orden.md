---
name: ventas-cotizacion-orden
description: "De cotización a orden de venta, calendario de cobros y registro de cobros."
scope: baseline
agent: ventas
version: v0.2.0
process_key: extension.ventas_cotizacion
catalog_area: extension
sources:
  - "REQ 4.k notas (CRM y Proyectos)"
  - "ESQ erp_11_crm.sql, erp_01 (crm_quote_discount)"
---

# ventas-cotizacion-orden

De cotización a orden de venta, calendario de cobros y registro de cobros.

## Pasos

1. Crear la cotización (`crm.quotes`, `crm.quote_lines`; versiones con `crm.new_quote_version`). Un descuento pide aprobación `crm_quote_discount`.
2. Al aceptarse, crear la orden de venta (`crm.create_sales_order`) y su calendario de cobros (`crm.build_payment_schedule`).
3. Registrar cada cobro (`crm.record_customer_payment`) y contabilizarlo (`crm.post_customer_payment`).

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 4.k notas (CRM y Proyectos)
- ESQ erp_11_crm.sql, erp_01 (crm_quote_discount)
