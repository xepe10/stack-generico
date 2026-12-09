---
name: rrhh-planilla
description: "Prepara la planilla y pide aprobación para pagarla."
scope: baseline
agent: rrhh
version: v0.2.0
process_key: planilla.preparacion
catalog_area: planilla
sources:
  - "GUIA 1.6.7"
  - "REQ 3.3"
  - "ESQ erp_04, erp_10"
---

# rrhh-planilla

Prepara la planilla y pide aprobación para pagarla.

## Pasos

1. Actualizar estado de colaboradores (`hr.refresh_employee_status`) y saldos de vacaciones (`hr.ensure_vacation_years`).
2. Leer asistencia de Operaciones (`hr.attendance_punches`).
3. Preparar `hr.payroll_runs` y líneas.
4. Pedir aprobación `payroll_payment` antes de pagar.

## Pendientes

- PENDIENTE: Alcance de planilla para clientes nuevos (REQ 3.3).
- PENDIENTE: Periodicidad.

## Fuentes

- GUIA 1.6.7
- REQ 3.3
- ESQ erp_04, erp_10
