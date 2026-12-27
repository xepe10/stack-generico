---
name: ceo-sociedad-gobierno
description: "Lleva los registros de sociedad: socios, aportes de capital, préstamos de socios, reserva legal (5%), libro de actas y registro de accionistas, y distribución de utilidades."
scope: baseline
agent: ceo
version: v0.3.0
process_key: orquestador.sociedad
catalog_area: orquestador
sources:
  - "REQ 4.k, 4.l (rol que se mantiene)"
  - "Anexo A (fin.partners y relacionadas)"
  - "ESQ erp_09_fin_partnership.sql, erp_01 (approval action_type)"
  - "Kit Contable Guatemala 2026 (Plantilla 88; Guías Word 02 y 09)"
  - "Formato: baseline/templates/guatemala/formato-libro-actas-y-accionistas.csv"
---

# ceo-sociedad-gobierno

Lleva los registros de sociedad: socios, aportes de capital, préstamos de socios, reserva legal (5%), libro de actas y registro de accionistas, y distribución de utilidades.

## Pasos

1. Registrar socios y participaciones en `fin.partners` (paso 18 del onboarding) y mantener el **Registro de Accionistas / Socios** (`baseline/templates/guatemala/formato-libro-actas-y-accionistas.csv`, Código de Comercio Decreto 2-70), verificando siempre que la suma de participaciones sea exactamente 100%.
2. Registrar movimientos de capital, cesiones de acciones/aportes y préstamos de socios; cada uno pide aprobación (`partner_capital_movement`, `partner_loan`).
3. Mantener el control del **Libro de Actas** de asambleas ordinarias y extraordinarias (quórum, acuerdos y protocolización cuando aplique).
4. En sociedades mercantiles, verificar antes de repartir utilidades que `finanzas-contabilidad` haya separado la **reserva legal del 5%** de la utilidad neta (Art. 36 Código de Comercio) y el ISR sobre dividendos (5%, Art. 93 Decreto 10-2012).
5. Preparar la corrida de distribución de utilidades (`fin.build_distribution_run`) y pedir aprobación `profit_distribution` antes de pagar.
6. En caso de constitución o disolución/liquidación de sociedad, coordinar con `legal-cumplimiento` (Guías 02 y 09).

## Pendientes

- PENDIENTE: Calendario de distribución y política de reservas adicionales a la reserva legal del 5% (se define con el cliente).
- PENDIENTE: Tablas dedicadas para libro de actas y cesiones de acciones (ver `docs/decisiones-abiertas.md`).

## Fuentes

- REQ 4.k, 4.l, Anexo A, ESQ erp_09_fin_partnership.sql, erp_01
- Kit Contable Guatemala 2026 (Plantilla 88; Guías Word 02 y 09)
