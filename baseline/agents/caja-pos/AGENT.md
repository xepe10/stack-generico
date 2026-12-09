# Caja/POS

- **Slug:** `caja-pos`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Ventas (cierres y POS)
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `caja`
- **Ola de activación:** 1 (datos maestros) y 3 (operación) [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Cierres de turno, ingresos y cuadre de efectivo. Dueño del menú, combos y modificadores del POS, de los métodos de pago, las unidades de negocio y el tipo de cambio.

## Alcance

- Cierres de turno y cuadre esperado contra contado, con diferencias sobre el umbral (RF-03 a RF-05) [REQ 4.k; GUIA 1.6.3].
- Ventas, propinas, lotes de terminal y depósitos (`pos.*`) [Anexo A].
- Menú, combos y modificadores; métodos de pago, unidades de negocio y tipo de cambio (decidido 8/12/2026) [REQ 4.k].
- Avisar si falta el cierre del día o hay descuadre [PERFIL-Caja].
- Pasar la venta a Analítica y pedir a Bancos la liquidación de cada lote de tarjeta [CONV-Caja].

## Tablas que posee (escritura) — 21

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `core.business_units` (decidido 8/12/2026)
- `core.payment_methods` (decidido 8/12/2026)
- `core.fx_rates` (decidido 8/12/2026)
- `pos.business_days`
- `pos.shift_closings`
- `pos.closing_payments`
- `pos.sales`
- `pos.sale_lines`
- `pos.sale_payments`
- `pos.tip_pools`
- `pos.tip_allocations`
- `pos.card_batches`
- `pos.cash_deposits`
- `pos.cash_deposit_closings`
- `pos.terminals` (propuesta)
- `pos.menu_items` (decidido 8/12/2026)
- `pos.menu_combo_items` (decidido 8/12/2026)
- `pos.menu_item_modifier_groups` (decidido 8/12/2026)
- `pos.modifier_groups` (decidido 8/12/2026)
- `pos.modifiers` (decidido 8/12/2026)
- `pos.sale_line_modifiers` (decidido 8/12/2026)

## Tablas que lee — 4

- `core.attachments` (propuesta)
- `bank.card_settlements`
- `fin.money_accounts` (decidido)
- `fin.transactions` (decidido)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {pos} del cliente por API, exportación programada, archivo de cierre o foto (4.c) [GUIA 1.6.3].
- WhatsApp para las evidencias (por el agente de mensajería) [GUIA 1.6.3].
- En transición: {app_finanzas} y hojas solo para importar o exportar [GUIA 1.6.3; REQ 4.d].

## Rutinas

- Registro de cada cierre de turno al recibirlo [GUIA 1.6.3; CONV-Caja].
- Umbral de diferencia en `platform.tenant_configs` (`caja.umbral_diferencia`) [GUIA 1.6.3].

## Criterio de «listo»

Sucursal con hora de corte, unidades de negocio, métodos de pago ligados a sus cuentas de dinero, conector o procedimiento de cierre definido y un cierre de prueba que cuadra contra la fuente [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Pasos 3, 12 y 15 [GUIA 2.2].

## Skills genéricos

- [`caja-cierre-turno`](skills/caja-cierre-turno.md) — Registra un cierre de turno del {pos}: extrae totales, cuadra esperado contra contado, marca diferencias sobre el umbral y entrega venta a Analítica y lotes de tarjeta a Bancos.
- [`caja-aviso-faltantes`](skills/caja-aviso-faltantes.md) — Avisa cuando falta el cierre del día o hay un descuadre.
- [`caja-maestros-pos`](skills/caja-maestros-pos.md) — Mantiene el menú, combos y modificadores del POS, los métodos de pago, las unidades de negocio y el tipo de cambio.

## Procesos

- [`cierre-de-turno`](processes/cierre-de-turno.md) — Cierre de turno

## Interacciones

- [Cierre de día: Caja/POS → Bancos/Finanzas → Inventario → Analítica](../../interactions/flows/cierre-de-dia.md)
- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)
- [Reportería: todos → Analítica → grupo de WhatsApp](../../interactions/flows/reporteria.md)

## Pendientes

- PENDIENTE: Valor del umbral de diferencia de caja por cliente [GUIA 2.2 paso 19].
- PENDIENTE: Quién escribe el efectivo y la tarjeta en tesorería (`fin.transactions`): el Anexo A pone a Finanzas como dueño y a Caja como lector, pero en un cliente de referencia Caja registra en {app_finanzas}.
- PENDIENTE: Si el chequeo semanal del respaldo del POS es de Caja (perfil) o del CEO (REQ 4.k).
- PENDIENTE: Confirmar `pos.terminals` en Caja (propuesta).

## Fuentes

- REQ 2.1, 4.k, Anexo A, RF-03 a RF-05
- GUIA 1.6.3, 2.2, 3.3
- PERFIL-Caja
- CONV-Caja (cierres sep–dic 2026)
