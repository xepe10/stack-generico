# Bancos (soporte de Finanzas y Contabilidad)

- **Slug:** `bancos`
- **Tipo:** Agente de soporte (línea base)
- **Área según la 4.k:** Finanzas y contabilidad (sub-rol: cuentas bancarias y conciliaciones)
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `bancos`
- **Ola de activación:** 1 (cuentas) [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Cuentas bancarias, estados de cuenta, movimientos, liquidaciones de tarjeta (LIQ POS), saldos y conciliaciones. En la sección 4.k, el área de Finanzas y contabilidad la cubren Finanzas y Contabilidad, Bancos (cuentas y conciliaciones) y Facturación (DTE): Bancos es un sub-rol de esa área.

## Alcance

- Ingerir y clasificar movimientos; dejar pendientes los no identificados (RF-06) [REQ 5.1].
- Conciliar liquidaciones de tarjeta contra ventas con tarjeta y movimientos (RF-07) [REQ 5.1].
- Conciliaciones (`fin.reconciliations`, propuesta) [Anexo A].
- Reportar el depósito/liquidación del cierre del POS cuando Caja lo pide [PERFIL-Bancos].
- Alertar movimientos raros, depósitos faltantes o descuadres [PERFIL-Bancos].
- No hace transferencias ni pagos sin OK explícito del dueño [PERFIL-Bancos; RNF-10].

## Tablas que posee (escritura) — 8

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `bank.bank_accounts`
- `bank.statements`
- `bank.movements`
- `bank.classification_rules`
- `bank.card_settlements`
- `bank.balance_snapshots`
- `fin.reconciliations` (propuesta)
- `fin.reconciliation_items` (propuesta)

## Tablas que lee — 6

- `pos.card_batches`
- `pos.cash_deposits`
- `pos.cash_deposit_closings`
- `pos.terminals` (propuesta)
- `fin.money_accounts` (decidido)
- `fin.transactions` (decidido)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {banco} del cliente: estado de cuenta CSV/PDF o automatización web con intervención humana para el login (4.c) [GUIA 1.6.14].
- En transición: {app_finanzas} [REQ 2.1].

## Rutinas

- Conciliación banco contra libro (en un cliente de referencia, cada noche ~20:20) [CONV-Bancos].
- Búsqueda de liquidaciones de tarjeta pedidas por Caja (en un cliente de referencia, por la mañana ~08:40) [CONV-Bancos].

## Criterio de «listo»

Cada cuenta registrada con saldo de apertura validado y un estado de cuenta ingerido sin duplicados [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 8 [GUIA 2.2].

## Skills genéricos

- [`bancos-conciliacion-diaria`](skills/bancos-conciliacion-diaria.md) — Concilia los movimientos del {banco} contra el libro de tesorería y deja pendientes los no identificados.
- [`bancos-liquidaciones-tarjeta`](skills/bancos-liquidaciones-tarjeta.md) — Ubica en el {banco} la liquidación (LIQ) de cada lote de tarjeta que pide Caja y la entrega con aprobación.

## Procesos

- [`conciliacion-bancaria`](processes/conciliacion-bancaria.md) — Conciliación bancaria diaria
- [`liquidacion-de-tarjeta`](processes/liquidacion-de-tarjeta.md) — Liquidación de lotes de tarjeta

## Interacciones

- [Cierre de día: Caja/POS → Bancos/Finanzas → Inventario → Analítica](../../interactions/flows/cierre-de-dia.md)
- [Reportería: todos → Analítica → grupo de WhatsApp](../../interactions/flows/reporteria.md)

## Pendientes

- PENDIENTE: Confirmar `fin.reconciliations` en Bancos (propuesta, decisión 19).
- PENDIENTE: Flujo de login y 2FA de la banca en la Opción A (decisión 14).

## Fuentes

- REQ 2.1, 4.k, Anexo A, RF-06, RF-07
- GUIA 1.6.14, 2.2 paso 8, 3.3
- PERFIL-Bancos
- CONV-Bancos (conciliaciones nov–dic 2026)
