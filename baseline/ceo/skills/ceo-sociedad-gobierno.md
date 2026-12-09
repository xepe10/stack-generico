---
name: ceo-sociedad-gobierno
description: "Lleva los registros de sociedad: socios, aportes de capital, préstamos de socios y distribución de utilidades."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.sociedad
catalog_area: orquestador
sources:
  - "REQ 4.k, 4.l (rol que se mantiene)"
  - "Anexo A (fin.partners y relacionadas)"
  - "ESQ erp_09_fin_partnership.sql, erp_01 (approval action_type)"
---

# ceo-sociedad-gobierno

Lleva los registros de sociedad: socios, aportes de capital, préstamos de socios y distribución de utilidades.

## Pasos

1. Registrar socios y participaciones en `fin.partners` (paso 18 del onboarding).
2. Registrar movimientos de capital y préstamos de socios; cada uno pide aprobación (`partner_capital_movement`, `partner_loan`).
3. Preparar la corrida de distribución de utilidades (`fin.build_distribution_run`) y pedir aprobación `profit_distribution` antes de pagar.

## Pendientes

- PENDIENTE: Calendario de distribución y política de reservas (no está en las fuentes).

## Fuentes

- REQ 4.k, 4.l (rol que se mantiene)
- Anexo A (fin.partners y relacionadas)
- ESQ erp_09_fin_partnership.sql, erp_01 (approval action_type)
