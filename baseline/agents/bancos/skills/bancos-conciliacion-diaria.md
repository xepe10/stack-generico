---
name: bancos-conciliacion-diaria
description: "Concilia los movimientos del {banco} contra el libro de tesorería y deja pendientes los no identificados."
scope: baseline
agent: bancos
version: v0.2.0
process_key: bancos.conciliacion
catalog_area: bancos
params: [banco, app_finanzas, cuentas_bancarias]
sources:
  - "REQ RF-06, RF-07, 4.k"
  - "PERFIL-Bancos"
  - "CONV-Bancos (conciliaciones nocturnas nov–dic 2026)"
---

# bancos-conciliacion-diaria

Concilia los movimientos del {banco} contra el libro de tesorería y deja pendientes los no identificados.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{banco}`
- `{app_finanzas}`
- `{cuentas_bancarias}`

## Pasos

1. Descargar o leer los movimientos del {banco} (estado de cuenta o automatización con intervención humana).
2. Registrar en el libro los movimientos nuevos, sin duplicados, siempre categorizados; los que el banco no identifica (por ejemplo ACH sin beneficiario) quedan en «Pendiente» y se pregunta al dueño.
3. Comparar saldo por cuenta entre banco y libro; explicar cada diferencia (por ejemplo, liquidaciones que esperan OK).
4. Registrar la conciliación en `fin.reconciliations` / `fin.reconciliation_items`.
5. Reportar al dueño el resultado y las diferencias conocidas.

## Reglas

- No inventa movimientos.
- No hace transferencias ni pagos sin OK explícito del dueño.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ RF-06, RF-07, 4.k
- PERFIL-Bancos
- CONV-Bancos (conciliaciones nocturnas nov–dic 2026)
