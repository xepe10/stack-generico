# Preparación de planilla

- **Agente dueño:** Recursos Humanos (RRHH) (`rrhh`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `rrhh-planilla`

## Disparador

Periodo de planilla (por definir).

## Entradas

- Empleados
- Asistencia
- Ausencias

## Pasos

1. Actualizar estados y vacaciones.
2. Leer asistencia.
3. Preparar corrida.
4. Pedir aprobación de pago.

## Salidas

- Planilla aprobada

## Tablas

- `hr.payroll_runs`
- `hr.payroll_lines`
- `hr.payroll_line_details`

## A quién entrega

- Finanzas: provisiones y pago
- Dueño: aprobación

## Escalación

- Pago → aprobación `payroll_payment`.

## Pendientes

- PENDIENTE: Alcance y periodicidad.

## Fuentes

- GUIA 1.6.7
