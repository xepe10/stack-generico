# Barmin — Despliegue en Supabase (PG17)

En un cliente nuevo se aplica primero solo `erp_01_platform_base.sql`; los demás módulos se agregan cuando el cliente activa cada área. Ver [instalación progresiva](README.md#instalación-progresiva).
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
