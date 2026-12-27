# Preparación de planilla mensual, IGSS e ISR asalariados

- **Agente dueño:** Recursos Humanos (RRHH) (`rrhh`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `rrhh-planilla`, `rrhh-expediente`, `rrhh-prestaciones-igss-y-liquidacion`
- **Formato:** `baseline/templates/guatemala/formato-planilla-y-igss.csv`

## Disparador

- Cada período de pago de planilla (quincenal o mensual).
- Cierre mensual: preparación de Planilla Electrónica del IGSS (vence día 20 del mes siguiente) y retenciones de ISR de asalariados (entero por `finanzas-contabilidad` en SAT-1331 dentro de los primeros 10 días hábiles del mes siguiente).

## Entradas

- Expedientes de empleados (`hr.employees`, salario ordinario, DPI, NIT, No. afiliación IGSS)
- Asistencia y horas extraordinarias de Operaciones (`hr.attendance_punches`)
- Ausencias, vacaciones gozadas y descuentos autorizados
- Parámetros laborales vigentes (`baseline/templates/guatemala/parametros-fiscales-laborales-gt.csv`)

## Pasos

1. Actualizar estado de colaboradores (`hr.refresh_employee_status`) y saldos de vacaciones (`hr.ensure_vacation_years`). Verificar que ningún salario ordinario esté debajo del salario mínimo vigente (referencia 2026 CE1 Guatemala no agrícola: Q4,002.28 sin bonificación; verificar CE2 fuera del departamento de Guatemala).
2. Leer asistencia de Operaciones (`hr.attendance_punches`) y calcular **horas extraordinarias** con recargo mínimo legal del 50% según jornada (diurna 8h, mixta 7h, nocturna 6h).
3. Preparar `hr.payroll_runs` y líneas aplicando:
   - Bonificación incentivo mensual: Q250.00 (Decretos 78-89 / 37-2001; no afecta IGSS, sí suma para ISR).
   - Cuota laboral IGSS: 4.83% sobre salario devengado sin bonificación incentivo.
   - Cuotas patronales: IGSS 10.67% + IRTRA 1.00% + INTECAP 1.00% = 12.67% adicional al salario.
   - Retención mensual de ISR asalariados según proyección anual (Decreto 10-2012 Arts. 72–73 y Decreto 13-2026: deducción personal Q48,000 + Q3,024 extraordinaria solo 2026; desde 01/01/2027 12 salarios mínimos no agrícolas; tramo 5% hasta Q300,000, luego Q15,000 + 7% excedente).
4. Generar **boletas de pago** individuales y actualizar el **Libro de Salarios** (obligatorio y autorizado ante MINTRAB si la empresa tiene 10 o más trabajadores).
5. Preparar la **Planilla Mensual del IGSS** (por afiliado: No. afiliación, DPI, salario devengado, días, cuotas laboral/patronal/IRTRA/INTECAP) y entregar el resumen de retenciones de ISR a `finanzas-contabilidad` para entero en SAT-1331.
6. Pedir aprobación `payroll_payment` al dueño en lenguaje claro antes de pagar.

## Salidas

- Planilla aprobada y boletas de pago
- Planilla mensual IGSS lista para presentación y pago (vence día 20)
- Monto de retención ISR asalariados entregado a `finanzas-contabilidad`
- Libro de Salarios actualizado (si aplica ≥10 trabajadores)

## Tablas

- `hr.employees`
- `hr.payroll_runs`
- `hr.payroll_lines`
- `hr.payroll_line_details`

## A quién entrega

- Finanzas y Contabilidad: totales para póliza de planilla, provisiones, pago IGSS y entero SAT-1331
- Dueño: aprobación `payroll_payment`

## Escalación

- Pago → aprobación `payroll_payment`.
- Nuevo trabajador sin número de afiliación IGSS → gestionar inscripción con formulario DRPT-59.

## Pendientes

- PENDIENTE: Periodicidad exacta (quincenal o mensual) por cliente (se define en onboarding).

## Fuentes

- GUIA 1.6.7, ESQ erp_04, erp_10
- Kit Contable Guatemala 2026: Plantillas 17, 22, 43, 44, 50, 51, 52, 73 y Guía 04 (IGSS y MINTRAB)
