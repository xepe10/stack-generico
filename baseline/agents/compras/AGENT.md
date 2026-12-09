# Compras

- **Slug:** `compras`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Compras
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 2 [GUIA 1.7]
- **Versión:** v0.2.0

## Definición

Analiza los niveles de inventario para pedir a proveedores, crea las órdenes de compra y los presupuestos de compra, y lleva a los proveedores, incluidas las alianzas estratégicas con sus metas, descuentos y porcentajes de retorno.

## Alcance

- Analizar niveles de inventario y proponer pedidos [REQ 4.k; MEM 8/12].
- Órdenes de compra y sus líneas (`inv.purchases`, `inv.purchase_lines`), dueño de escritura desde el 8/12/2026 [REQ 4.k; Anexo A].
- Presupuestos de compra — sin tabla en la línea base (brecha) [REQ 4.k].
- Proveedores (`core.suppliers`, propuesto) y alianzas estratégicas [REQ 4.k; Anexo A].

## Tablas que posee (escritura) — 3

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `core.suppliers` (propuesto)
- `inv.purchases` (decidido 8/12/2026)
- `inv.purchase_lines` (decidido 8/12/2026)

## Tablas que lee — 0

- Ninguna asignada explícitamente en el Anexo A.

Lecturas que la GUIA 1.6.5 agrega y que el Anexo A no lista: `inv.stock_levels`, `inv.products`, `fel.documents`. PENDIENTE: agregarlas al Anexo A.

Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- Ninguna propia en la línea base; proveedores por archivo o desde {sistema_inventario} [GUIA 1.6.5].
- Envío de órdenes a proveedores por {canal_proveedores} — PENDIENTE, siempre con aprobación [GUIA 1.6.5; RNF-10].

## Rutinas

- Propuesta de pedido según mínimos y existencias; seguimiento de órdenes `draft` y `ordered`. Frecuencia: PENDIENTE con cada cliente [GUIA 1.6.5].

## Criterio de «listo»

Proveedores cargados y deduplicados; productos con mínimos [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 11 (proveedores) y, para mínimos, paso 14 [GUIA 2.2].

## Skills genéricos

- [`compras-propuesta-pedido`](skills/compras-propuesta-pedido.md) — Analiza niveles de inventario y arma la propuesta de pedido a proveedores.
- [`compras-orden-de-compra`](skills/compras-orden-de-compra.md) — Crea y da seguimiento a la orden de compra (draft → ordered) y su envío al proveedor.
- [`compras-proveedores`](skills/compras-proveedores.md) — Mantiene el maestro de proveedores sin duplicados.

## Procesos

- [`ciclo-orden-de-compra`](processes/ciclo-orden-de-compra.md) — Ciclo de la orden de compra

## Interacciones

- [Compras: Inventario → Compras → Proveedor → Inventario → Finanzas y Facturación](../../interactions/flows/compras.md)
- [Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas](../../interactions/flows/eventos-proyectos.md)

## Pendientes

- PENDIENTE: Tabla de presupuestos de compra: no existe; Compras la crea en la base del cliente y la registra en la matriz [REQ 4.k brechas].
- PENDIENTE: Tabla de recepción separada de la orden: no existe; la orden y la recepción comparten `inv.purchases` [REQ 4.k brechas].
- PENDIENTE: Canal de envío de órdenes a proveedores (correo o WhatsApp) [GUIA 1.6.5].
- PENDIENTE: Quién pasa `inv.purchases.status` a `invoiced` cuando llega el DTE (la columna existe; ninguna fuente asigna el paso).
- PENDIENTE: Dónde se guardan las metas, descuentos y porcentajes de retorno de las alianzas (no hay tabla).

## Fuentes

- REQ 4.k (decisión 8/12/2026), Anexo A
- GUIA 1.6.5, 2.2 paso 11, 3.3, 3.4
- MEM 8/12
- PERFIL-Inventario (propone pedidos con confirmación del dueño)
