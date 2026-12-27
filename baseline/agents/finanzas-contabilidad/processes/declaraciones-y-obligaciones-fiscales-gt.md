# Declaraciones y obligaciones fiscales — Guatemala

- **Agente dueño:** Finanzas y Contabilidad (`finanzas-contabilidad`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `finanzas-impuestos-gt`, `finanzas-cierre-periodo`
- **Referencia:** `baseline/processes/calendario-fiscal-gt.md`, `baseline/templates/guatemala/parametros-fiscales-laborales-gt.csv`, `baseline/templates/guatemala/checklist-obligaciones-por-regimen.csv`

## Disparador

- Perfil fiscal configurado en `acct.tax_profiles` y vencimiento próximo del calendario fiscal (alerta con al menos 7 días de anticipación).
- Por pago: al pagar a proveedores del Régimen Opcional Simplificado, no residentes o emitir Factura Especial (FESP).

## Entradas

- Libros de Compras y Ventas conciliados contra FEL por `facturacion` (sin anulados).
- Constancias de retención de IVA recibidas/practicadas y constancias de retención de ISR.
- Planilla mensual y proyección/liquidación de ISR de asalariados de `rrhh`.
- Balanza de comprobación, Estado de Resultados, Balance General y depreciaciones del período.
- Parámetros vigentes de `acct.statutory_rates` (referencia 2026: `parametros-fiscales-laborales-gt.csv`).

## Pasos

1. **Verificar obligaciones activas del cliente** según `checklist-obligaciones-por-regimen.csv` (régimen IVA, régimen ISR, agente de retención, empleados, inmuebles, vehículos, no residentes, rentas de capital).
2. **IVA mensual (vence último día hábil del mes siguiente):**
   - *Régimen General (SAT-2237, 12%):* conciliar ventas gravadas/exentas, débito fiscal, compras gravadas, crédito fiscal, remanente del mes anterior y retenciones de IVA recibidas. Verificar combustibles (el IDP nunca genera crédito fiscal).
   - *Pequeño Contribuyente (SAT-2046, 5%):* calcular 5% sobre ingresos brutos facturados menos retenciones recibidas. Monitorear acumulado anual contra el límite de Q500,285 (2026) y alertar al dueño al superar el 80%.
   - *RetenIVA (si es Agente de Retención):* calcular y enterar retenciones practicadas (referencia 15% sobre IVA de facturas ≥ Q2,500 `[por confirmar umbral y porcentaje según tipo de agente]`).
   - *Facturas Especiales (FESP):* retener y enterar 12% de IVA y 5% de ISR `[por confirmar tasa ISR según caso]` sobre la base sin IVA.
3. **ISR mensual, trimestral y anual:**
   - *Opcional Simplificado (SAT-1311, primeros 10 días hábiles del mes siguiente):* sobre ingresos sin IVA menos retenciones recibidas y exentos: 5% hasta Q30,000 mensuales y 7% sobre el excedente. Presentar declaración anual informativa (31 de marzo).
   - *Régimen sobre Utilidades (trimestral SAT-1361 en primeros 10 días hábiles tras el trimestre; anual SAT-1411 al 31 de marzo):* 25% sobre renta imponible (cierre parcial o renta estimada 8% en trimestral), conciliando gastos no deducibles (Plantilla 20), depreciaciones máximas Art. 28 y acreditando pagos trimestrales e ISO.
   - *Retenciones de ISR (SAT-1331, primeros 10 días hábiles del mes siguiente):* consolidar retenciones a proveedores (Opcional Simplificado, base > Q2,500 editable), empleados (según proyección `rrhh`) y no residentes (tasas según tipo de renta/convenio). Emitir constancias por pago.
   - *Rentas de capital (SAT-1321):* 10% general (arrendamiento de inmuebles deduce 30% de renta bruta); 5% dividendos.
4. **ISO trimestral (SAT-1608, último día hábil del mes siguiente al trimestre):**
   - Calcular 1% anual / 4 sobre el mayor entre Activo Neto o Ingresos Brutos del año anterior (si Activo Neto > 4× Ingresos Brutos, usar Ingresos Brutos). Controlar el acreditamiento ISO→ISR o ISR→ISO según opción elegida (Art. 11 Decreto 73-2008).
5. **Otros impuestos aplicables:**
   - *IUSI (trimestral, Municipalidad):* vivienda/residencial/uso mixto exento (0); comercial 3/6/9 por millar según matrícula fiscal (Decreto 15-98 ref. Decreto 18-2026).
   - *Timbres Fiscales (3%, Decreto 37-92):* contratos y documentos afectos.
   - *Circulación de Vehículos (enero–31 de julio, SAT):* verificar pago de cada placa de la flota.
6. **Conciliar Libros vs. Declaración (Plantilla 85):** no avanzar si existe diferencia sin explicar entre libros y borrador de formulario.
7. **Pedir aprobación al dueño** (`file_tax_return` para presentar y `pay_bill` / pago para enterar) en lenguaje sencillo, indicando monto exacto, fecha límite y cuenta de pago. En caso de atraso, estimar mora (0.0667% diario Art. 92 CT), interés resarcitorio (`[por confirmar tasa vigente]`) y multa (Q50/día, máx. Q1,000), aclarando que la SAT liquida el monto definitivo.
8. **Archivar formulario presentado y boleta pagada** en `acct.tax_filings` y confirmar al dueño.

## Salidas

- Borradores conciliados de declaraciones SAT/Municipales
- Registro en `acct.tax_filings` con comprobante de presentación y pago
- Alertas de límite Pequeño Contribuyente o atrasos

## Tablas

- `acct.tax_profiles`
- `acct.statutory_rates`
- `acct.tax_filings`
- `acct.journal_entries`
- `fin.transactions`

## A quién entrega

- Dueño: solicitud de aprobación en lenguaje claro y confirmación de pago
- Analítica: carga fiscal y márgenes por vistas

## Escalación

- Diferencia no resuelta entre FEL/Libros y declaración → detener presentación y escalar al dueño/contador.
- Presentación o pago fuera de plazo → estimar recargos y escalar al dueño.

## Fuentes

- Kit Contable Guatemala 2026: Plantillas 01–27, 60, 61, 62, 63, 72, 85 y Sistema Contable Guatemala (`Parametros`).
- Decreto 27-92 (IVA), Decreto 20-2006 (RetenIVA), Decreto 10-2012 (ISR), Decreto 13-2026, Decreto 73-2008 (ISO), Decreto 15-98 y 18-2026 (IUSI), Decreto 37-92 (Timbres), Código Tributario Decreto 6-91.
