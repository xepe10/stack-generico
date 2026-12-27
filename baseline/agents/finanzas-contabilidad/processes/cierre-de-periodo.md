# Cierre de periodo mensual

- **Agente dueño:** Finanzas y Contabilidad (`finanzas-contabilidad`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `finanzas-cierre-periodo`, `finanzas-impuestos-gt`, `finanzas-libros-y-estados-financieros`
- **Checklist:** `baseline/templates/guatemala/checklist-cierre-mensual.md`

## Disparador

Fin de mes (iniciar el primer día hábil del mes siguiente para cumplir vencimientos de ISR/retenciones en primeros 10 días hábiles, IGSS al día 20 e IVA al último día hábil).

## Entradas

- DTE emitidos/recibidos y conciliación FEL vs. Libros de `facturacion`
- Conciliación bancaria de `bancos` y cierres de turno de `caja-pos`
- Inventario valuado de `inventario`
- Planilla y cuotas IGSS de `rrhh`
- Activos fijos, vales de caja chica y pólizas del mes

## Pasos

1. Verificar recepción de todos los documentos del mes (compras, ventas, bancos, caja chica, planilla).
2. Confirmar con `facturacion` la conciliación FEL vs. Libros de Compras y Ventas (0 diferencias sin explicar).
3. Confirmar con `bancos` la conciliación bancaria y liquidar caja chica si corresponde.
4. Generar depreciación del mes (`acct.generate_depreciation`) y provisiones laborales (`acct.generate_labor_provisions`: Bono 14, aguinaldo, vacaciones, indemnización).
5. Conciliar Libros vs. Declaraciones (IVA, ISR, retenciones, ISO si es cierre trimestral) y preparar borradores (`acct.prepare_vat_filing` y formularios aplicables).
6. Pedir aprobaciones al dueño (`file_tax_return` para declaraciones, `close_period` para cerrar el período) en lenguaje sencillo.
7. Emitir Estados Financieros del mes (Estado de Resultados, Balance General, Flujo de Efectivo) y entregar resumen al dueño y a `analitica`.

## Salidas

- Periodo contable cerrado (`acct.fiscal_periods`)
- Declaraciones preparadas/presentadas y comprobantes archivados
- Estados Financieros mensuales

## Tablas

- `acct.journal_entries`
- `acct.depreciation_schedules`
- `acct.labor_provisions`
- `acct.tax_filings`
- `acct.fiscal_periods`
- `fin.period_closes`

## A quién entrega

- Dueño: aprobaciones `close_period`, `file_tax_return` y resumen ejecutivo
- Analítica: estados financieros por vistas

## Escalación

- Póliza descuadrada → la base la rechaza (guardián de pólizas).
- Diferencia entre FEL/Libros y declaración → pausar presentación y escalar al dueño.

## Pendientes

- PENDIENTE: Día exacto de corte interno por cliente (se define en onboarding).

## Fuentes

- GUIA 1.6.6, ESQ erp_06
- Kit Contable Guatemala 2026: Plantillas 60, 85, 89
