# Grupos de WhatsApp: estructura recomendada

- **Versión:** v0.2.0
- **Estado:** propuesta. Es la estructura que recomienda la oferta comercial; «se ajusta a cada negocio». Los integrantes de Operaciones y Alertas los propuso el CEO y el dueño no los ha confirmado.

| Grupo | Para qué | Quiénes | Agente que publica o lee (propuesta) |
|---|---|---|---|
| Reportes / Gerencia | Ventas, costos e indicadores del día | Dueños y gerencia | Analítica (por el agente de mensajería) |
| Caja | Cierres de turno y diferencias de caja | Cajeros y administración | Lee: WhatsApp → Caja/POS. Publica: Caja/POS (diferencias, faltantes) |
| Inventario | Conteos, faltantes, reposición y recepción de pedidos | Bodega, barra y cocina | Inventario |
| Compras y proveedores | Pedidos y órdenes de compra | Encargado de compras | Compras |
| Operaciones / Personal | Turnos, avisos al equipo y mantenimiento | Gerencia y encargados de turno | Operaciones y Mantenimiento |
| Alertas | Avisos de procesos pendientes o incumplidos | Dueños, gerencia y responsables de cada área | Cualquier agente que detecte un incumplimiento |

## Reglas

- Cada grupo y su ruta se registran en `clients/<cliente>/client.yaml` → `whatsapp.grupos` y `whatsapp.rutas`.
- El agente de mensajería no responde en masa a grupos sin regla explícita (PERFIL-WhatsApp).
- Un mensaje a un grupo externo al negocio pide aprobación (RNF-10).

## Ejemplo de ruta por cliente

- Un grupo de cortes de caja nocturnos (**CAJA <CLIENTE>**) con una ruta `caja-nocturna` hacia Caja en modo `forward_only` (se registra en `clients/<cliente>/routes/`). Los demás grupos se crean según el onboarding.

## Pendientes

- PENDIENTE: Confirmar los grupos y sus integrantes por cliente.
- PENDIENTE: Agente que publica en cada grupo (columna de la tabla: propuesta).

## Fuentes

- OFERTA (GROUPS y RESULTS)
- PERFIL-WhatsApp
- clients/<cliente>/routes/<ruta>.json
