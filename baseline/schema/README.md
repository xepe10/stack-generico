# Barmin — Esquema ERP de la línea base

- **Origen:** migraciones erp_01 a erp_21 (Supabase / PG17) al 8/12/2026, sin datos de ningún cliente.
- **Contenido:** 11 esquemas, 154 tablas y 27 vistas [REQ 4.k]. Más 2 tablas propuestas de `legal` que **no** están en las migraciones [REQ 4.k, RF-33].

| Carpeta | Qué tiene |
|---|---|
| `migrations/` | erp_01 a erp_21, en orden. Ver `SUPABASE_README.md` para las adaptaciones a Supabase. |
| (seeds) | Los seeds de alta de cada cliente viven en la cuenta de Grok Bot del cliente (`clients/<slug>/seeds/`). Patrón de alta: `clients/_template/seeds/tenant.sql.template` (GUIA 1.4). |
| `tests/` | `smoke_test.sql` (283 pruebas OK con 01 a 21 según el README). |

## Tablas del registro de versiones por cliente

- `platform.process_catalog`: procesos versionados; `scope` `core` (línea base) o `tenant` (cliente, con `tenant_id`); `process_key`, `version` (`core.semver`: `^v\d+\.\d+(\.\d+)?$`), `content_md`, `status` draft/released/deprecated.
- `platform.process_releases`: puntero canal → versión por proceso (`canary`, `stable`), con `previous_version` para revertir.
- `platform.tenant_process_pins`: versión congelada por tenant (canal `pinned`).
- `platform.tenant_agents`: agentes por tenant con `agent_kind`, `allowed_modules`, `scopes`, llave (prefijo y hash).
- `platform.get_process(process_key)`: devuelve la versión de cliente si existe (`scope = tenant`); si no, la fijada o la del canal del tenant.

## Brechas

- PENDIENTE: Migración del esquema `legal` (RF-33, RF-34).
- PENDIENTE: CHECK de `platform.process_catalog.area` sin Ventas, Compras, Operaciones, Proyectos, Legal, Marketing ni Mantenimiento (GUIA 1.4).
- PENDIENTE: CHECK de `platform.tenant_modules.module` sin `legal`.
- PENDIENTE: Tablas para la bitácora de migraciones por cliente (RF-31) y la matriz agente-tablas del cliente (RF-32).
- PENDIENTE: Tabla de presupuestos de compra y tabla de recepción separada (REQ 4.k).
- PENDIENTE: `connector_type` para correo (GUIA 2.2 paso 6).
