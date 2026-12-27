# Libros contables y estados financieros (NIIF PYMES)

- **Agente dueño:** Finanzas y Contabilidad (`finanzas-contabilidad`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `finanzas-libros-y-estados-financieros`, `finanzas-cierre-periodo`
- **Referencia:** `baseline/templates/guatemala/catalogo-cuentas-niif-pymes-gt.csv`, `baseline/templates/guatemala/checklist-cierre-mensual.md`

## Disparador

- Mensual: al cierre de cada mes contable.
- Anual: al cierre del ejercicio fiscal (31 de diciembre) para declaración anual ISR (31 de marzo) y asamblea.

## Entradas

- Pólizas del período (`acct.journal_entries`, `acct.journal_lines`).
- Activos fijos (`acct.fixed_assets`), conciliaciones bancarias (`bancos`), inventario valuado (`inventario`), planilla y provisiones (`rrhh`), CxC y CxP.

## Pasos

1. **Mantener el catálogo de cuentas NIIF PYMES** (`fin.accounts`, basado en `catalogo-cuentas-niif-pymes-gt.csv`), separando gastos deducibles y no deducibles (cuenta `6.1.20`).
2. **Validar libros legales obligatorios** (Código de Comercio, Decreto 2-70):
   - Libro Diario (partidas cuadradas; guardián de pólizas impide descuadres).
   - Libro Mayor y Balance de Comprobación (sumas y saldos cuadrados).
   - Libro de Inventarios (conciliado con Kardex costo promedio de `inventario`).
   - Libro de Estados Financieros.
3. **Registrar partidas recurrentes y de ajuste/cierre:**
   - Depreciaciones fiscales máximas anuales (Art. 28 Decreto 10-2012 `[por confirmar tasas vigentes en portal.sat.gob.gt]`: edificios 5%, maquinaria/vehículos/mobiliario 20%, equipo de cómputo 33.33%, herramientas/porcelana/cristalería 25%, terrenos 0%).
   - Provisiones laborales mensuales: Bono 14 (8.33%), aguinaldo (8.33%), vacaciones (4.17%), indemnización (8.33%).
   - Estimación de cuentas incobrables (límite fiscal 3% sobre CxC, Art. 21 Decreto 10-2012).
   - En cierre anual de sociedades mercantiles: reserva legal del 5% de la utilidad neta (Art. 36 Código de Comercio).
4. **Emitir Estados Financieros NIIF PYMES:**
   - Estado de Resultados
   - Balance General (Estado de Situación Financiera)
   - Estado de Flujo de Efectivo (método indirecto)
   - Estado de Cambios en el Patrimonio
   - Conciliación fiscal contable-tributaria para SAT-1411 (si aplica) y papeles de trabajo.

## Salidas

- Balanza de Comprobación cuadrada y Estados Financieros del período
- Insumos listos para `analitica` (razones financieras, punto de equilibrio, presupuesto vs. real)

## Tablas

- `fin.accounts`
- `acct.journal_entries`
- `acct.journal_lines`
- `acct.account_balances`
- `acct.fixed_assets`
- `acct.depreciation_schedules`
- `acct.labor_provisions`

## A quién entrega

- Dueño: resumen ejecutivo en lenguaje claro (sin jerga contable innecesaria)
- Analítica: saldos y estados financieros por vistas
- CEO: utilidad neta y reserva legal para distribución de utilidades

## Fuentes

- Kit Contable Guatemala 2026: Plantillas 28–39, 53, 64, 75 y Sistema Contable Guatemala.
- Código de Comercio (Decreto 2-70), NIIF para las PYMES, Decreto 10-2012 Arts. 21 y 28.
