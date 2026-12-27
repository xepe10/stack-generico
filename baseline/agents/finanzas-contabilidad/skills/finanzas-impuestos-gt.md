---
name: finanzas-impuestos-gt
description: "Prepara, concilia y controla declaraciones e impuestos de Guatemala (IVA, ISR, ISO, retenciones, FESP, IUSI, timbres y circulación) con parámetros vigentes y aprobación del dueño."
scope: baseline
agent: finanzas-contabilidad
version: v0.3.0
process_key: contabilidad.impuestos_gt
catalog_area: contabilidad
sources:
  - "Kit Contable Guatemala 2026 (Plantillas 01-27, 60-63, 72, 85; Sistema Contable GT)"
  - "Calendario fiscal: baseline/processes/calendario-fiscal-gt.md"
  - "ESQ erp_06_acct_logic.sql, erp_01 (file_tax_return)"
---

# finanzas-impuestos-gt

Prepara, concilia y controla declaraciones e impuestos de Guatemala (IVA, ISR, ISO, retenciones, FESP, IUSI, timbres y circulación) con parámetros vigentes y aprobación del dueño.

## Parámetros y referencias

- Perfil fiscal del negocio en `acct.tax_profiles` y tasas editables en `acct.statutory_rates`.
- Referencia de tasas y bases legales 2026: `baseline/templates/guatemala/parametros-fiscales-laborales-gt.csv`.
- Calendario de vencimientos: `baseline/processes/calendario-fiscal-gt.md`.

## Pasos

1. Activar únicamente las obligaciones aplicables al perfil del cliente (`baseline/templates/guatemala/checklist-obligaciones-por-regimen.csv`).
2. Para **IVA**: preparar SAT-2237 (Régimen General 12%, con remanente de crédito fiscal y retenciones) o SAT-2046 (Pequeño Contribuyente 5%, monitoreando el límite anual de Q500,285 con alerta al 80%). Controlar RetenIVA (si es agente) y Facturas Especiales (FESP: 12% IVA + 5% ISR `[por confirmar tasa según caso]`).
3. Para **ISR**: preparar SAT-1311 (Opcional Simplificado mensual 5%/7% sobre tramo Q30,000), o SAT-1361 trimestral + SAT-1411 anual (Utilidades 25%, separando gastos deducibles y no deducibles). Consolidar SAT-1331 (retenciones a proveedores base > Q2,500, asalariados y no residentes) y SAT-1321 (rentas de capital 10% / dividendos 5%).
4. Para **ISO** (SAT-1608 trimestral, 1% anual/4): calcular base (mayor entre activo neto o ingresos brutos, regla 4×) y llevar el control de acreditamiento ISO↔ISR.
5. Para **otros impuestos**: controlar IUSI trimestral (comercial 3/6/9 por millar; vivienda/mixto 0 según Decreto 18-2026), Timbres Fiscales (3%) y Circulación de Vehículos (antes del 31 de julio).
6. Conciliar siempre Libros vs. Declaración (diferencia Q0.00) antes de pedir aprobación `file_tax_return` al dueño en lenguaje claro, sin jerga innecesaria.
7. Si existe atraso, estimar mora (0.0667% diario), interés resarcitorio (`[por confirmar tasa vigente]`) y multa (Q50/día, máx. Q1,000), aclarando que la SAT determina el monto final.

## Reglas

- Nunca presenta ni paga impuestos sin aprobación explícita del dueño.
- Nunca muestra contraseñas o credenciales en el chat; cualquier acceso se gestiona por el formulario seguro / Vault.
- Aclarar siempre que las tasas son de referencia y no sustituyen la revisión de un Contador Público y Auditor autorizado.

## Pendientes

- PENDIENTE: Confirmar en `portal.sat.gob.gt` los valores marcados `[por confirmar]` (umbral y % RetenIVA por tipo de agente, tasa de interés resarcitorio vigente y tasas Art. 28).
- PENDIENTE: Ampliar `acct.tax_filings` / tablas auxiliares si se requiere seguimiento nativo de ISO, IUSI, timbres, FESP y retenciones a no residentes (ver `docs/decisiones-abiertas.md`).

## Fuentes

- Kit Contable Guatemala 2026 (Plantillas 01–27, 60–63, 72, 85; Sistema Contable GT)
- ESQ erp_06_acct_logic.sql, erp_01
