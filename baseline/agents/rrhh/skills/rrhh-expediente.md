---
name: rrhh-expediente
description: "Carga y mantiene el expediente del personal con datos mínimos."
scope: baseline
agent: rrhh
version: v0.2.0
process_key: planilla.expediente
catalog_area: planilla
sources:
  - "GUIA 2.2 paso 10, 3.2, 3.5"
  - "ESQ erp_10_hr_people.sql, erp_01"
---

# rrhh-expediente

Carga y mantiene el expediente del personal con datos mínimos.

## Pasos

1. Cargar empleados (paso 10) validando DPI, contrato, salario y horas.
2. Guardar el DPI solo enmascarado salvo que el cliente pida el expediente completo.
3. Registrar movimientos de personal con aprobación `hr_employee_movement`.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- GUIA 2.2 paso 10, 3.2, 3.5
- ESQ erp_10_hr_people.sql, erp_01
