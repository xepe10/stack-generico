# Conciliación FEL y Libro Electrónico (LET / IECV)

- **Agente dueño:** Facturación (`facturacion`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `facturacion-conciliacion-fel-y-let`, `facturacion-ingesta-dte`
- **Formato:** `baseline/templates/guatemala/formato-libros-iva-y-let-sat.csv`

## Disparador

Al cierre de cada mes (o semanalmente en negocios de alto volumen), antes de que `finanzas-contabilidad` prepare la declaración de IVA e ISR.

## Entradas

- Reporte de DTE emitidos y recibidos descargado del Visor IVA de la SAT o del `{certificador_fel}`
- Registros en `fel.documents`, `fel.document_lines`, `fel.withholdings`
- Libro de Compras y Ventas del período

## Pasos

1. Cargar el detalle del Visor IVA / `{certificador_fel}` clasificando cada documento en Recibido (Compra) o Emitido (Venta) y su Estado (Vigente / Anulado).
2. Excluir de los totales todos los documentos con estado **Anulado** (dejarlos trazados con Q0.00).
3. Conciliar documento por documento contra el Libro de Compras y Ventas (Plantilla 11):
   - Detectar DTE presentes en FEL (SAT) pero ausentes en el libro (facturas olvidadas).
   - Detectar registros en el libro ausentes en FEL (posibles anulaciones o errores de digitación).
   - Detectar diferencias de monto o NIT.
4. Verificar que las **Facturas Especiales (FESP)** estén identificadas con DPI/CUI del vendedor y pasen a `finanzas-contabilidad` para retención de IVA e ISR.
5. Generar el archivo de Libro de Compras y Libro de Ventas en el formato de carga SAT **LET / IECV** (Art. 57 «D» Ley del IVA; verificar encabezados contra plantilla oficial vigente de la SAT) y entregarlo a `finanzas-contabilidad`.

## Salidas

- Reporte de conciliación FEL vs. Libro (0 diferencias pendientes)
- Libros de Compras y Ventas listos para carga SAT (LET / IECV) y declaración SAT-2237 / SAT-2046

## Tablas

- `fel.documents`
- `fel.document_lines`
- `fel.withholdings`
- `platform.data_quality_issues`

## A quién entrega

- Finanzas y Contabilidad: libros conciliados y alertas de FESP / retenciones
- Compras: DTE recibidos vinculados a proveedores
- Caja/POS: diferencias FEL emitidos vs. ventas POS (`fel_pos_mismatch`)

## Escalación

- Documentos en FEL sin soporte en libro o diferencias de monto → avisar a `finanzas-contabilidad` y al dueño antes de declarar.

## Fuentes

- Kit Contable Guatemala 2026: Plantillas 01, 02, 03, 09, 11, 86, 87; Guía 08 (SAT NIT, RTU y FEL).
- Ley del IVA, Decreto 27-92 Art. 37 Reglamento y Art. 57 «D» (IECV/LET).
