---
name: finanzas-tesoreria
description: "Lleva el libro de caja, cuentas de dinero, liquidación de caja chica, tabla de préstamos, presupuesto maestro y flujo de caja proyectado."
scope: baseline
agent: finanzas-contabilidad
version: v0.3.0
process_key: contabilidad.tesoreria
catalog_area: contabilidad
params: [app_finanzas]
sources:
  - "REQ 4.k notas (libro de caja), Anexo A"
  - "GUIA 3.2 (saldos de apertura)"
  - "Kit Contable Guatemala 2026 (Plantillas 42, 58, 59, 67, 81, 82)"
---

# finanzas-tesoreria

Lleva el libro de caja, cuentas de dinero, liquidación de caja chica, tabla de préstamos, presupuesto maestro y flujo de caja proyectado.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{app_finanzas}`

## Pasos

1. Registrar transacciones en `fin.transactions` sobre `fin.money_accounts` y mantener saldos de apertura validados.
2. Controlar **Caja Chica** (`fin.petty_cash_*`, formato `baseline/templates/guatemala/formato-conciliacion-bancaria-y-caja-chica.md`): registrar cada vale separando IVA recuperable (FEL) y gasto sin IVA; solicitar reposición con aprobación cuando el saldo baje del mínimo definido.
3. Llevar el control de **préstamos bancarios** (capital, intereses, cuota y saldo amortizado) y **flujo de caja proyectado** frente al presupuesto maestro anual (`fin.budgets`).
4. En transición, conciliar con {app_finanzas}.

## Pendientes

- PENDIENTE: Si la {app_finanzas} actual sigue como herramienta (decisión 5).
- PENDIENTE: Quién escribe el efectivo del cierre y la tarjeta liquidada en cada cliente.

## Fuentes

- REQ 4.k notas, Anexo A, GUIA 3.2
- Kit Contable Guatemala 2026 (Plantillas 42, 58, 59, 67, 81, 82)
