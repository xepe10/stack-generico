# Inventario

- **Slug:** `inventario`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Inventario
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `inventario`
- **Ola de activación:** 3 [GUIA 1.7]
- **Versión:** v0.3.0

## Definición

Existencias, mínimos y alertas de reposición. Lleva las órdenes de compra pendientes de recibir, recibe los pedidos, valida la carga a inventario y hace los conteos, las producciones y los costos de inventario. Producción y recetas son un área opcional dentro de Inventario.

## Alcance

- Existencias, mínimos y alertas de reposición (RF-10) [REQ 4.k].
- Órdenes pendientes de recibir, recepción y validación de carga; en `inv.purchases` solo actualiza `received_date` y `status` [REQ 4.k; Anexo A].
- Movimientos (kardex), conteos, producciones, costos y consumo por día de negocio (RF-09, RF-10) [REQ 4.k].
- Reportar datos maestros sospechosos sin corregirlos solo (RF-11) [GUIA 1.6.4].
- Recetas (propuesta) [Anexo A].

## Tablas que posee (escritura) — 12

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `inv.products`
- `inv.categories`
- `inv.units`
- `inv.locations`
- `inv.movements`
- `inv.counts`
- `inv.count_lines`
- `inv.stock_levels`
- `inv.product_cost_history`
- `inv.daily_consumption`
- `inv.recipes` (propuesta)
- `inv.recipe_lines` (propuesta)

Además, en `inv.purchases` (de Compras) actualiza solo `received_date` y `status` [REQ 4.k].

## Tablas que lee — 4

- `platform.date_attribution_rules`
- `core.suppliers` (propuesto)
- `inv.purchases` (decidido 8/12/2026)
- `inv.purchase_lines` (decidido 8/12/2026)


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {sistema_inventario} por API, exportación de kardex o automatización web con manejo de sesión (4.c) [GUIA 1.6.4].

## Rutinas

- Consumo diario al costo y alertas por mínimos [GUIA 1.6.4].
- Regla de fecha de negocio en `platform.date_attribution_rules`, nunca en las instrucciones [GUIA 3.2].

## Criterio de «listo»

Productos con categoría, unidad y costo válido; bodegas o barras; conteo inicial o existencias de arranque; regla de fecha de negocio registrada si aplica [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Pasos 14 y 15 [GUIA 2.2].

## Skills genéricos

- [`inventario-consumo-diario`](skills/inventario-consumo-diario.md) — Calcula el consumo al costo por día de negocio desde el kardex del {sistema_inventario}, aplicando la regla de atribución de fecha del cliente.
- [`inventario-conteo-diario`](skills/inventario-conteo-diario.md) — Registra el conteo físico (o los ajustes que lo reflejan) del día y avisa cuando no se hizo.
- [`inventario-recepcion-compra`](skills/inventario-recepcion-compra.md) — Recibe un pedido, valida lo que entra contra la orden y carga el inventario.
- [`inventario-alertas-minimos`](skills/inventario-alertas-minimos.md) — Detecta productos bajo el mínimo y avisa a Compras.
- [`inventario-calidad-maestros`](skills/inventario-calidad-maestros.md) — Reporta datos maestros sospechosos sin corregirlos solo.

## Procesos

- [`consumo-diario`](processes/consumo-diario.md) — Consumo diario al costo
- [`recepcion-de-pedido`](processes/recepcion-de-pedido.md) — Recepción de pedido y carga a inventario

## Referencias contables y de valuación (Guatemala)

- Valuación de inventario mediante Kardex a costo promedio ponderado (Kit Contable GT Plantilla 54) para alimentar el Libro de Inventarios (Plantilla 32) y, en negocios con transformación/cocina/producción, el Estado de Costo de Producción conforme NIIF PYMES Sección 13 (Plantilla 76).

## Interacciones

- [Cierre de día: Caja/POS → Bancos/Finanzas → Inventario → Analítica](../../interactions/flows/cierre-de-dia.md)
- [Compras: Inventario → Compras → Proveedor → Inventario → Finanzas y Facturación](../../interactions/flows/compras.md)
- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)
- [Reportería: todos → Analítica → grupo de WhatsApp](../../interactions/flows/reporteria.md)

## Pendientes

- PENDIENTE: Horario de la rutina de consumo por cliente (en un cliente de referencia ~13:45–14:00, ver `clients/<cliente>/client.yaml`).
- PENDIENTE: El perfil actual de Inventario todavía dice que es dueño de compras; desde el 8/12/2026 es de Compras (corregir el perfil).
- PENDIENTE: Confirmar recetas en Inventario (propuesta, decisión 19).

## Fuentes

- REQ 2.1, 2.2, 4.k, Anexo A, RF-09 a RF-11
- GUIA 1.6.4, 2.2, 3.2, 3.3
- PERFIL-Inventario
- CONV-Inventario
- MEM 8/12
