---
name: facturacion-conciliacion-fel-y-let
description: "Concilia los DTE del Visor IVA SAT contra los Libros de Compras y Ventas y genera el formato de carga SAT LET / IECV sin duplicados ni anulados."
scope: baseline
agent: facturacion
version: v0.3.0
process_key: facturacion.conciliacion_let
catalog_area: facturacion
params: [certificador_fel]
sources:
  - "Kit Contable Guatemala 2026 (Plantillas 01, 02, 03, 09, 11, 86, 87; Guía 08)"
  - "Formato: baseline/templates/guatemala/formato-libros-iva-y-let-sat.csv"
---

# facturacion-conciliacion-fel-y-let

Concilia los DTE del Visor IVA SAT contra los Libros de Compras y Ventas y genera el formato de carga SAT LET / IECV sin duplicados ni anulados.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{certificador_fel}`

## Pasos

1. Consolidar los DTE emitidos y recibidos del período desde `{certificador_fel}` o Visor IVA SAT; separar bienes y servicios, gravados y exentos, y excluir anulados de los totales.
2. Cruzar número de autorización/DTE, fecha, NIT y monto contra el Libro de Compras y Ventas; reportar faltantes, sobrantes y diferencias de monto.
3. Señalar Facturas Especiales (FESP) y compras de combustibles (recordando que el IDP no genera IVA) para `finanzas-contabilidad`.
4. Preparar el exporte en estructura LET / IECV (ver `baseline/templates/guatemala/formato-libros-iva-y-let-sat.csv`), confirmando encabezados con la plantilla oficial vigente de la SAT.

## Reglas

- No emite, anula ni modifica DTE.
- Recordar al equipo facturar siempre con el NIT del cliente cuando lo solicite, no solo a Consumidor Final (CF).
- Nunca muestra contraseñas en el chat.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- Kit Contable Guatemala 2026 (Plantillas 01, 02, 03, 09, 11, 86, 87; Guía 08)
