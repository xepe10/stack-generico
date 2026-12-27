# Recursos Humanos (RRHH)

- **Slug:** `rrhh`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Recursos humanos
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `planilla`
- **Ola de activación:** 2 [GUIA 1.7]
- **Versión:** v0.3.0

## Definición

Contrataciones, expediente del personal, contratos laborales, planilla, vacaciones, ausencias, evaluaciones de desempeño y encuestas de clima. Solo lee las provisiones laborales, que son de Finanzas y Contabilidad.

## Alcance

- Organización, expediente, movimientos, compensación [Anexo A].
- Ausencias, vacaciones, planilla, desempeño y clima [Anexo A].

## Tablas que posee (escritura) — 27

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `hr.climate_dimensions` (propuesto)
- `hr.climate_question_options` (propuesto)
- `hr.climate_questions` (propuesto)
- `hr.climate_response_answers` (propuesto)
- `hr.climate_responses` (propuesto)
- `hr.climate_surveys` (propuesto)
- `hr.climate_templates` (propuesto)
- `hr.departments` (propuesto)
- `hr.employee_compensation` (propuesto)
- `hr.employee_movements` (propuesto)
- `hr.employees` (propuesto)
- `hr.eval_factor_options` (propuesto)
- `hr.eval_factors` (propuesto)
- `hr.eval_sections` (propuesto)
- `hr.eval_templates` (propuesto)
- `hr.job_descriptions` (propuesto)
- `hr.job_positions` (propuesto)
- `hr.leave_requests` (propuesto)
- `hr.leave_types` (propuesto)
- `hr.pay_concepts` (propuesto)
- `hr.payroll_line_details` (propuesto)
- `hr.payroll_lines` (propuesto)
- `hr.payroll_runs` (propuesto)
- `hr.performance_cycles` (propuesto)
- `hr.performance_review_answers` (propuesto)
- `hr.performance_reviews` (propuesto)
- `hr.vacation_balances` (propuesto)

## Tablas que lee — 4

- `hr.attendance_punches` (decidido)
- `hr.shift_schedules` (decidido)
- `hr.shift_templates` (decidido)
- `acct.labor_provisions` (decidido)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Hoja o archivo de planilla y expedientes para la carga inicial [GUIA 1.6.7].
- Biométrico (`biometric`) si existe — lo usa Operaciones [GUIA 1.6.7].

## Rutinas

- Estado del colaborador según ausencias aprobadas (`hr.refresh_employee_status`) [GUIA 1.6.7].
- Saldos de vacaciones (`hr.ensure_vacation_years`) [GUIA 1.6.7].
- Preparación de planilla; el pago requiere aprobación `payroll_payment` [GUIA 1.6.7].

## Criterio de «listo»

Empleados cargados sin errores de validación, conceptos de planilla y tipos de ausencia sembrados; para planilla, conceptos mapeados a cuentas [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 10 [GUIA 2.2].

## Skills genéricos

- [`rrhh-expediente`](skills/rrhh-expediente.md) — Carga y mantiene el expediente del personal con datos mínimos.
- [`rrhh-planilla`](skills/rrhh-planilla.md) — Prepara la planilla mensual/quincenal de Guatemala (horas extra, IGSS, IRTRA, INTECAP, ISR asalariados y boletas) y pide aprobación.
- [`rrhh-prestaciones-igss-y-liquidacion`](skills/rrhh-prestaciones-igss-y-liquidacion.md) — Calcula Bono 14, aguinaldo, vacaciones, liquidación/indemnización, trámites IGSS/MINTRAB e ISR anual de asalariados.

## Procesos

- [`preparacion-de-planilla`](processes/preparacion-de-planilla.md) — Preparación de planilla mensual, IGSS e ISR asalariados
- [`prestaciones-y-liquidacion-laboral`](processes/prestaciones-y-liquidacion-laboral.md) — Prestaciones laborales, IGSS, MINTRAB y liquidación

## Interacciones

- Ver `baseline/interactions/matrix.md`.

## Pendientes

- PENDIENTE: Si la planilla entra en alcance para clientes nuevos (REQ 3.3 la deja fuera) [GUIA 1.6.7].
- PENDIENTE: Periodicidad de planilla por cliente.
- PENDIENTE: Confirmar las asignaciones de `hr` en RRHH (propuesto).

## Fuentes

- REQ 4.k, Anexo A, 3.3
- GUIA 1.5, 1.6.7, 2.2 paso 10, 3.3
