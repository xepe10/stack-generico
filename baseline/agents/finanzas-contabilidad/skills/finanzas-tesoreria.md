---
name: finanzas-tesoreria
description: "Lleva el libro de caja y las cuentas de dinero (tesorería)."
scope: baseline
agent: finanzas-contabilidad
version: v0.2.0
process_key: contabilidad.tesoreria
catalog_area: contabilidad
params: [app_finanzas]
sources:
  - "REQ 4.k notas (libro de caja), Anexo A"
  - "GUIA 3.2 (saldos de apertura)"
---

# finanzas-tesoreria

Lleva el libro de caja y las cuentas de dinero (tesorería).

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{app_finanzas}`

## Pasos

1. Registrar transacciones en `fin.transactions` sobre `fin.money_accounts`.
2. Mantener los saldos de apertura validados (paso 9).
3. En transición, conciliar con {app_finanzas}.

## Pendientes

- PENDIENTE: Si la {app_finanzas} actual sigue como herramienta (decisión 5).
- PENDIENTE: Quién escribe el efectivo del cierre y la tarjeta liquidada (hoy, en el cliente de referencia, lo hacen Caja y Bancos en su app de finanzas).

## Fuentes

- REQ 4.k notas (libro de caja), Anexo A
- GUIA 3.2 (saldos de apertura)
