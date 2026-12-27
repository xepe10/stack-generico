# Barmin — Esquema ERP de la línea base

- **Origen:** migraciones erp_01 a erp_21 (Supabase / PG17) al 8/12/2026, sin datos de ningún cliente.
- **Contenido:** 11 esquemas, 154 tablas y 27 vistas [REQ 4.k]. Más 2 tablas propuestas de `legal` que **no** están en las migraciones [REQ 4.k, RF-33].

| Carpeta | Qué tiene |
|---|---|
| `migrations/` | erp_01 a erp_21, en orden. Ver `SUPABASE_README.md` para las adaptaciones a Supabase. |
| (seeds) | Los seeds de alta de cada cliente viven en la cuenta de Grok Bot del cliente (`clients/<slug>/seeds/`). Patrón de alta: `clients/_template/seeds/tenant.sql.template` (GUIA 1.4). |
| `tests/` | `smoke_test.sql` (283 pruebas OK con 01 a 21 según el README). |

## Instalación progresiva

Instrucción del dueño del 26/12/2026. Todo esto es interno: el cliente no recibe preguntas ni explicaciones técnicas.

1. **Inicio.** Cuando las cinco credenciales de Supabase estén en la bóveda (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWKS_URL` y `SUPABASE_DB_URL`), Barmin CEO aplica automáticamente solo `migrations/erp_01_platform_base.sql`, desde la raíz de la copia de `stack-generico`, con `psql "$SUPABASE_DB_URL" -X -v ON_ERROR_STOP=1 --single-transaction -q -f baseline/schema/migrations/erp_01_platform_base.sql`: 17 tablas de `platform` y los esquemas de negocio vacíos. No aplica `erp_02` a `erp_21` en ese momento.
2. **Activación de un área.** Cuando el cliente dice que sí a activar un área, Barmin CEO aplica en silencio solo los módulos que esa área necesita, junto con sus dependencias, antes de activar el agente:

| Área que activa el cliente | Módulos |
|---|---|
| Bancos | `erp_02` (datos compartidos, empleados, finanzas básicas y bancos); `erp_03` y `erp_04` cuando necesite liquidaciones de tarjeta o conciliaciones |
| Caja/POS, inventario, compras y facturación FEL | `erp_02`, `erp_03`; `erp_08` si usa el POS en vivo |
| Finanzas y contabilidad | `erp_02`, `erp_03`, `erp_04`, `erp_05`, `erp_06`; `erp_07` para caja chica |
| Sociedad y socios | `erp_02`; `erp_09` y sus dependencias para movimientos de socios |
| Operaciones (turnos y asistencia) | `erp_02` |
| Recursos Humanos | `erp_02`, `erp_04`, `erp_10` |
| Ventas y proyectos | `erp_02`, `erp_03`, `erp_11` |
| Analítica | Las vistas de `erp_13` a `erp_17` que correspondan a las áreas ya activas |
| WhatsApp, marketing y mantenimiento | Usan la base mínima y los módulos de las áreas con las que trabajan |
| Legal y cumplimiento | Sus tablas todavía no existen en estas migraciones (ver «Brechas») |

3. **Dependencias.** Aplicar cada módulo posterior con el mismo `psql "$SUPABASE_DB_URL"`, usando `-X -v ON_ERROR_STOP=1 --single-transaction -q` y `-f` para el archivo correspondiente. Antes de aplicar un archivo, revisar sus referencias a tablas, tipos y funciones. Aplicar primero las dependencias que falten, en orden numérico, y omitir lo que ya esté aplicado. No recrear ni borrar tablas existentes. Si una parte de un archivo depende de un área que el cliente no activó, aplicar solo lo necesario para el área activa, siempre que quede consistente.
4. **Seguridad, vistas e índices.** `erp_12` concentra RLS, políticas y auditoría; `erp_13` a `erp_18`, vistas y permisos; `erp_19` a `erp_21`, ajustes de funciones e índices. Después de crear la base mínima y después de cada módulo, aplicar en silencio las partes de estas migraciones que correspondan a los objetos ya creados, sin crear por ello módulos de áreas inactivas. Omitir políticas, triggers, índices y demás objetos que ya existan. No exponer los esquemas a `anon` ni a `authenticated` sin las políticas correspondientes. No cargar datos del cliente en tablas sin protección.
5. **Registro.** Anotar qué migraciones y partes se aplicaron en la carpeta del cliente, dentro de su cuenta de Grok Bot, e incluir ese registro en el respaldo de su Supabase. No modificar `stack-generico`.
6. **Pruebas.** `tests/smoke_test.sql` está preparado para el esquema completo; en una instalación parcial, verificar solo los objetos ya creados. Ejecutar la prueba completa únicamente cuando estén aplicadas todas las migraciones.
7. **Errores.** Si `psql "$SUPABASE_DB_URL"` no puede conectarse o una migración falla, resolverlo internamente con el proveedor. No imprimir ni registrar el valor de `SUPABASE_DB_URL`, no activar trazas de shell y no mostrar errores técnicos al cliente. No pedir al cliente que tome decisiones técnicas ni decirle que quedó listo.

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
