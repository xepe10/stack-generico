---
name: rrhh-planilla
description: "Prepara la planilla mensual/quincenal de Guatemala (horas extra, bonificación incentivo, IGSS 4.83%/10.67%, IRTRA 1%, INTECAP 1%, ISR asalariados y boletas) y pide aprobación para pagarla."
scope: baseline
agent: rrhh
version: v0.3.0
process_key: planilla.preparacion
catalog_area: planilla
sources:
  - "GUIA 1.6.7, REQ 3.3, ESQ erp_04, erp_10"
  - "Kit Contable Guatemala 2026 (Plantillas 17, 43, 44, 50, 51, 52; Guía 04)"
  - "Formato: baseline/templates/guatemala/formato-planilla-y-igss.csv"
---

# rrhh-planilla

Prepara la planilla mensual/quincenal de Guatemala (horas extra, bonificación incentivo, IGSS 4.83%/10.67%, IRTRA 1%, INTECAP 1%, ISR asalariados y boletas) y pide aprobación para pagarla.

## Pasos

1. Actualizar estado de colaboradores (`hr.refresh_employee_status`) y saldos de vacaciones (`hr.ensure_vacation_years`).
2. Leer asistencia de Operaciones (`hr.attendance_punches`) y calcular horas extra (+50% sobre hora ordinaria según jornada diurna 8h, mixta 7h o nocturna 6h).
3. Preparar `hr.payroll_runs` y líneas aplicando bonificación incentivo (Q250), IGSS laboral (4.83%), cuotas patronales (IGSS 10.67% + IRTRA 1% + INTECAP 1% = 12.67%) y retención mensual de ISR asalariados (Decreto 10-2012 y Decreto 13-2026).
4. Generar boletas de pago, actualizar Libro de Salarios (si ≥10 trabajadores) y preparar la Planilla Mensual IGSS (vence día 20 del mes siguiente).
5. Pedir aprobación `payroll_payment` al dueño en lenguaje claro antes de pagar y entregar los totales a `finanzas-contabilidad`.

## Pendientes

- PENDIENTE: Periodicidad exacta (quincenal o mensual) por cliente.

## Fuentes

- GUIA 1.6.7, REQ 3.3, ESQ erp_04, erp_10
- Kit Contable Guatemala 2026 (Plantillas 17, 43, 44, 50, 51, 52; Guía 04)
