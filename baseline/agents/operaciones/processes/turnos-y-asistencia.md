# Turnos y asistencia

- **Agente dueño:** Operaciones (`operaciones`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `operaciones-turnos-asistencia`

## Disparador

Publicación periódica de horarios (por definir).

## Entradas

- Plantillas de turno
- Empleados

## Pasos

1. Programar turnos.
2. Publicar.
3. Registrar marcas.

## Salidas

- Horarios y marcas

## Tablas

- `hr.shift_templates`
- `hr.shift_schedules`
- `hr.attendance_punches`

## A quién entrega

- RRHH: asistencia para planilla

## Escalación

- Marca faltante → aviso al encargado (por definir).

## Pendientes

- PENDIENTE: Periodicidad y medio de marcaje.

## Fuentes

- GUIA 1.6.8
