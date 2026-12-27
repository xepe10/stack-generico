---
name: rrhh-prestaciones-igss-y-liquidacion
description: "Calcula prestaciones laborales de Guatemala (Bono 14, aguinaldo, vacaciones, indemnización y finiquito), gestiona trámites IGSS/MINTRAB y la liquidación anual de ISR de asalariados."
scope: baseline
agent: rrhh
version: v0.3.0
process_key: planilla.prestaciones_gt
catalog_area: planilla
sources:
  - "Kit Contable Guatemala 2026 (Plantillas 17, 22, 44-49, 52, 73; Guía 04)"
  - "Calendario: baseline/processes/calendario-fiscal-gt.md"
---

# rrhh-prestaciones-igss-y-liquidacion

Calcula prestaciones laborales de Guatemala (Bono 14, aguinaldo, vacaciones, indemnización y finiquito), gestiona trámites IGSS/MINTRAB y la liquidación anual de ISR de asalariados.

## Pasos

1. Al contratar personal, guiar la inscripción patronal IGSS (DRPT-001, gratuito), registro de afiliados (DRPT-59), registro de firmas patronales (DR-301/DR-302) y Libro de Salarios MINTRAB si alcanza 10 o más trabajadores.
2. Calcular **Bono 14** (1 jul–30 jun, vence 15 de julio) y **Aguinaldo** (1 dic–30 nov, 50% al 15 de diciembre y 50% segunda quincena de enero), y llevar el control de **vacaciones** (15 días hábiles/año).
3. En caso de retiro o despido, preparar la **liquidación laboral (finiquito)** incluyendo prestaciones proporcionales e indemnización (Art. 82 Código de Trabajo) si es despido injustificado; pedir aprobación antes de pagar.
4. A inicio de año, preparar la **liquidación anual de ISR de asalariados** (incluyendo Planilla de IVA hasta Q12,000) y recordar el **Informe del Empleador al MINTRAB**.

## Reglas

- Explicar todos los cálculos al dueño en lenguaje sencillo, sin tecnicismos.
- Nunca ejecutar pagos sin aprobación explícita.

## Pendientes

- PENDIENTE: Tablas dedicadas en esquema `hr` para planillas IGSS, prestaciones y libro de salarios (ver `docs/decisiones-abiertas.md`).

## Fuentes

- Kit Contable Guatemala 2026 (Plantillas 17, 22, 44–49, 52, 73; Guía 04)
