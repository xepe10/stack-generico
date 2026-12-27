---
name: finanzas-libros-y-estados-financieros
description: "Mantiene el catálogo de cuentas NIIF PYMES, los libros contables legales de Guatemala, depreciaciones fiscales Art. 28 y la emisión de estados financieros."
scope: baseline
agent: finanzas-contabilidad
version: v0.3.0
process_key: contabilidad.libros_eeff
catalog_area: contabilidad
sources:
  - "Kit Contable Guatemala 2026 (Plantillas 28-39, 53, 64, 75; Sistema Contable GT)"
  - "Catálogo: baseline/templates/guatemala/catalogo-cuentas-niif-pymes-gt.csv"
  - "ESQ erp_06_acct_logic.sql"
---

# finanzas-libros-y-estados-financieros

Mantiene el catálogo de cuentas NIIF PYMES, los libros contables legales de Guatemala, depreciaciones fiscales Art. 28 y la emisión de estados financieros.

## Pasos

1. Usar el catálogo base NIIF para las PYMES (`baseline/templates/guatemala/catalogo-cuentas-niif-pymes-gt.csv`) en `fin.accounts`, separando explícitamente gastos no deducibles (`6.1.20`).
2. Verificar el cuadre de Libro Diario, Libro Mayor y Balance de Comprobación antes de cerrar cada mes.
3. Calcular depreciaciones mensuales sobre `acct.fixed_assets` respetando los porcentajes máximos del Art. 28 Decreto 10-2012 (`[por confirmar tasas vigentes]`) y las provisiones laborales mensuales (Bono 14 8.33%, aguinaldo 8.33%, vacaciones 4.17%, indemnización 8.33%).
4. Emitir Estado de Resultados, Balance General, Estado de Flujo de Efectivo (método indirecto) y Estado de Cambios en el Patrimonio (con reserva legal del 5% en sociedades mercantiles, Art. 36 Código de Comercio).
5. Explicar los resultados al dueño en lenguaje sencillo y práctico.

## Reglas

- Ninguna póliza descuadrada puede registrarse.
- Las cifras siempre salen de registros conciliados; si falta un cierre o conciliación, marcarlo explícitamente.

## Pendientes

- PENDIENTE: Confirmar tasas de depreciación vigentes del Art. 28 en `portal.sat.gob.gt`.

## Fuentes

- Kit Contable Guatemala 2026 (Plantillas 28–39, 53, 64, 75)
- ESQ erp_06_acct_logic.sql
