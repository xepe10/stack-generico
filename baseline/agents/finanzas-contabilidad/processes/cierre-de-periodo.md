# Cierre de periodo mensual

- **Agente dueño:** Finanzas y Contabilidad (`finanzas-contabilidad`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `finanzas-cierre-periodo`

## Disparador

Fin de mes (día por definir).

## Entradas

- Pólizas del mes
- Activos fijos
- Planilla

## Pasos

1. Depreciación.
2. Provisiones laborales.
3. Preparar IVA.
4. Cerrar periodo con aprobación.

## Salidas

- Periodo cerrado

## Tablas

- `acct.journal_entries`
- `acct.depreciation_schedules`
- `acct.labor_provisions`
- `acct.tax_filings`
- `acct.fiscal_periods`

## A quién entrega

- Dueño: aprobaciones `close_period`, `file_tax_return`
- Analítica: estados financieros por vistas

## Escalación

- Póliza descuadrada → la base la rechaza (guardián de pólizas).

## Pendientes

- PENDIENTE: Día del cierre.
- PENDIENTE: Alcance fiscal para clientes nuevos.

## Fuentes

- GUIA 1.6.6
- ESQ erp_06
