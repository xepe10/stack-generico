# Barmin — Despliegue en Supabase (PG17)

En un cliente nuevo se aplica primero solo `erp_01_platform_base.sql`; los demás módulos se agregan cuando el cliente activa cada área. Ver [instalación progresiva](README.md#instalación-progresiva).

## Conexión y ejecución de migraciones

Las cinco variables se guardan como `env_secret` en la bóveda de la cuenta del cliente: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWKS_URL` y `SUPABASE_DB_URL`. `SUPABASE_DB_URL` es la cadena de conexión a PostgreSQL del mismo proyecto, con TLS.

Barmin CEO ejecuta las migraciones directamente desde la raíz de la copia de `stack-generico`, sin el conector MCP de Supabase y sin intervención manual:

```bash
psql "$SUPABASE_DB_URL" -X -v ON_ERROR_STOP=1 --single-transaction -q -f baseline/schema/migrations/erp_01_platform_base.sql
```

Para los módulos posteriores usa el mismo comando, cambiando el archivo después de `-f`, solo cuando el cliente active el área correspondiente. Nunca imprimir ni registrar el valor de ninguna de estas variables, y nunca mencionar estos pasos técnicos al cliente.

## Historial del esquema

Migraciones 01..18 generadas por `build_supabase.py` desde `../src` (originales intactos).
Aplicadas el 2026-12-07 vía apply_migration. Adaptaciones:
1. Se quitan BEGIN/COMMIT (cada migración es una transacción).
2. pgcrypto y btree_gist `WITH SCHEMA extensions`.
3. `digest()` -> `extensions.digest()` (2 sitios).
4. `GRANT USAGE ON SCHEMA extensions` a erp_api, erp_bi_reader, erp_admin (al final de erp_18).
Probado en postgres:17 local: 154 tablas / 27 vistas / 289 políticas, 283 pruebas de humo OK.

## Mejoras posteriores (2026-12-07, aprobadas por el dueño: «Aplica»)
- `migrations/erp_19_function_search_path.sql`: `SET search_path = pg_catalog, platform, core, hr, fin, bank, pos, fel, inv, acct, crm, analytics, extensions` en las 139 funciones marcadas (ruta fija, no `''`, porque muchas referencian objetos sin calificar).
- `migrations/erp_20_revoke_rls_auto_enable.sql`: REVOKE EXECUTE de PUBLIC/anon/authenticated sobre `public.rls_auto_enable()` (condicional: solo si existe).
- `migrations/erp_21_fk_indexes.sql`: 322 índices `<tabla>_<cols>_fkidx` que cubren las FK marcadas (uno quedó truncado a 63 caracteres: `..._fkid`).
- Estas 3 no se generan con `build_supabase.py` (son archivos manuales añadidos después de 01..18).
- Los seeds de alta de cada cliente viven en su cuenta de Grok Bot (`clients/<slug>/seeds/`); patrón en `clients/_template/seeds/tenant.sql.template`.
Prueba local postgres:17 con 01..21 + tests/smoke_test.sql: 283 OK.
