-- =============================================================================
--  PLATAFORMA · ERP multi-tenant para restaurantes y bares (fuente única de verdad)
--  PostgreSQL 15+ / Supabase · Versión del modelo: 2.4.0 · 2026-12-01
--
--  Basado en la operación real de un bar de referencia: hojas de cálculo de ventas,
--    cierres, propinas, eventos, biométrico, inventario utilizado, facturación (DTE),
--    cuentas pendientes y resultados, una app de finanzas personales, exportes bancarios
--    (movimientos y liquidaciones de tarjeta), un sistema de inventario (maestro de
--    productos + kardex) y cierres de POS recibidos por WhatsApp.
--
--  Organización (un esquema por módulo; ver documentación):
--    platform  tenants, sucursales, configuración, conectores, ingesta cruda,
--              catálogo de procesos versionados, agentes, aprobaciones, auditoría
--    core      unidades de negocio, proveedores, clientes, métodos de pago,
--              tipos de cambio, evidencias
--    hr        empleados, horarios, asistencia (biométrico), planilla
--    fin       catálogo de cuentas (reemplaza categorías app de finanzas), cajas y
--              cuentas de dinero, transacciones, CxP, CxC, presupuestos,
--              socios/utilidades, conciliaciones, cierres de mes, KPI
--    bank      cuentas bancarias, estados de cuenta, movimientos, reglas de
--              clasificación, liquidaciones de tarjeta (LIQ POS), saldos
--    pos       días operativos, cierres de turno del POS, pagos, lotes de terminal,
--              ventas, propinas, eventos, depósitos de efectivo
--    fel       DTE emitidos y recibidos (SAT), líneas, retenciones
--    inv       bodegas/barras, categorías, productos, recetas, compras,
--              kardex, conteos, consumo atribuido por día de negocio
--    acct      contabilidad formal: ejercicios y periodos, pólizas de partida
--              doble, reglas de contabilización, activos fijos, depreciación,
--              perfil fiscal, declaraciones SAT y provisiones laborales (v2.0)
--    crm       CRM comercial genérico (v2.4): tipos de cliente, prospectos,
--              embudos y etapas, oportunidades, actividades, cotizaciones
--              versionadas, contratos, plan de cobros, anticipos, ejecución de
--              eventos/proyectos (bodas), personal, viáticos y costos
--    analytics vistas de solo lectura para agentes y dashboard
--
--  Reglas transversales:
--    * Toda tabla de negocio tiene tenant_id NOT NULL + RLS forzado.
--    * Llaves foráneas compuestas (tenant_id, x_id) -> imposible cruzar negocios.
--    * Idempotencia: (tenant_id, source_system, external_id) único + hash en
--      platform.raw_ingestions.
--    * Montos NUMERIC(14,2) en GTQ por defecto; cantidades y costos unitarios
--      NUMERIC(14,4) (el sistema de inventario maneja 4 decimales).
--    * Estados como text + CHECK (no ENUM) para migraciones sin bloqueo.
-- =============================================================================


CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;   -- gen_random_uuid(), digest()
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions; -- restricciones de exclusión por rango

CREATE SCHEMA IF NOT EXISTS platform;
CREATE SCHEMA IF NOT EXISTS core;
CREATE SCHEMA IF NOT EXISTS hr;
CREATE SCHEMA IF NOT EXISTS fin;
CREATE SCHEMA IF NOT EXISTS bank;
CREATE SCHEMA IF NOT EXISTS pos;
CREATE SCHEMA IF NOT EXISTS fel;
CREATE SCHEMA IF NOT EXISTS inv;
CREATE SCHEMA IF NOT EXISTS acct;
CREATE SCHEMA IF NOT EXISTS crm;
CREATE SCHEMA IF NOT EXISTS analytics;

-- -----------------------------------------------------------------------------
-- Roles (se crean solo si no existen; en Supabase conviven con anon,
-- authenticated y service_role). Ninguno tiene BYPASSRLS.
--   erp_api        rol del servidor API/MCP (los agentes nunca se conectan directo)
--   erp_bi_reader  dashboard (Metabase) – solo SELECT sobre analytics
--   erp_admin      operador de la plataforma (migraciones, catálogo de procesos)
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'erp_api') THEN
    CREATE ROLE erp_api NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'erp_bi_reader') THEN
    CREATE ROLE erp_bi_reader NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'erp_admin') THEN
    CREATE ROLE erp_admin NOLOGIN;
  END IF;
END $$;

-- -----------------------------------------------------------------------------
-- Dominios reutilizables (Guatemala)
-- -----------------------------------------------------------------------------
CREATE DOMAIN core.money AS numeric(14,2);
CREATE DOMAIN core.qty   AS numeric(14,4);
CREATE DOMAIN core.unit_cost AS numeric(14,4);
CREATE DOMAIN core.currency_code AS char(3)
  CHECK (VALUE ~ '^[A-Z]{3}$');
-- NIT normalizado sin guiones ni espacios; 'CF' = consumidor final.
-- Se aceptan hasta 13 dígitos porque FEL permite CUI como identificación del receptor.
CREATE DOMAIN core.nit AS text
  CHECK (VALUE ~ '^(CF|[0-9]{2,13}|[0-9]{1,12}K)$');
CREATE DOMAIN core.semver AS text
  CHECK (VALUE ~ '^v[0-9]+\.[0-9]+(\.[0-9]+)?$');

-- =============================================================================
-- CONTEXTO DE SESIÓN Y FUNCIONES DE SEGURIDAD
-- El servidor API/MCP abre cada transacción con:
--   SELECT set_config('app.tenant_id',      '<uuid>', true);
--   SELECT set_config('app.modules',        'pos,inv,bank,fel,hr,fin,acct,crm', true); -- o '*'
--   SELECT set_config('app.actor_type',     'agent', true);
--   SELECT set_config('app.actor_id',       '<tenant_agents.id>', true);
--   SELECT set_config('app.process_version','caja@v1.3', true);
-- En Supabase también se acepta el claim JWT "tenant_id" / "modules".
-- =============================================================================
CREATE OR REPLACE FUNCTION platform.jwt_claim(claim text)
RETURNS text LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> claim
$$;

CREATE OR REPLACE FUNCTION platform.current_tenant_id()
RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT COALESCE(
           NULLIF(current_setting('app.tenant_id', true), ''),
           platform.jwt_claim('tenant_id')
         )::uuid
$$;

-- Acceso por módulo (mínimo privilegio, RF-28 / RNF-23). Sin contexto = sin acceso.
CREATE OR REPLACE FUNCTION platform.has_module_access(module text)
RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT COALESCE(
           NULLIF(current_setting('app.modules', true), ''),
           platform.jwt_claim('modules'),
           ''
         ) IN ('*')
      OR module = ANY (string_to_array(
           replace(COALESCE(NULLIF(current_setting('app.modules', true), ''),
                            platform.jwt_claim('modules'), ''), ' ', ''), ','))
$$;

-- =============================================================================
-- MÓDULO PLATFORM
-- =============================================================================

-- Negocio (tenant). Razón social y NIT reales vienen de FEL (ej. emisor del negocio).
CREATE TABLE platform.tenants (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    slug              text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9][a-z0-9-]{1,62}$'),
    trade_name        text NOT NULL,                       -- nombre comercial
    legal_name        text,                                -- razón social
    nit               core.nit,
    country_code      char(2) NOT NULL DEFAULT 'GT',
    timezone          text NOT NULL DEFAULT 'America/Guatemala',
    base_currency     core.currency_code NOT NULL DEFAULT 'GTQ',
    plan              text NOT NULL DEFAULT 'basico'
                      CHECK (plan IN ('basico','estandar','completo','custom')),
    status            text NOT NULL DEFAULT 'onboarding'
                      CHECK (status IN ('onboarding','active','suspended','offboarded')),
    release_channel   text NOT NULL DEFAULT 'stable'
                      CHECK (release_channel IN ('canary','stable','pinned')),
    settings          jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE platform.branches (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code                 text NOT NULL,
    name                 text NOT NULL,
    address              text,
    timezone             text,                     -- NULL = zona del tenant
    business_day_cutoff  time NOT NULL DEFAULT '06:00',  -- ventas antes de esta hora cuentan para el día anterior
    opening_hours        jsonb NOT NULL DEFAULT '{}'::jsonb,
    is_active            boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code)
);

-- Usuarios del negocio que consultan/aprueban por WhatsApp o dashboard (RF-19, RF-20)
CREATE TABLE platform.app_users (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    full_name        text NOT NULL,
    email            text CHECK (email ~* '^[^@[:space:]]+@[^@[:space:]]+$'),
    phone_whatsapp   text CHECK (phone_whatsapp ~ '^\+?[0-9]{8,15}$'),
    role             text NOT NULL CHECK (role IN ('owner','admin','accountant','cashier','manager','readonly')),
    employee_id      uuid,                         -- FK diferida a hr.employees
    can_approve      boolean NOT NULL DEFAULT false,
    approval_limit   core.money,                   -- NULL = sin límite
    is_active        boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id)
);
CREATE UNIQUE INDEX app_users_tenant_phone_uq ON platform.app_users (tenant_id, phone_whatsapp) WHERE phone_whatsapp IS NOT NULL;

-- Módulos activos por tenant (RF-22): caja, inventario, bancos, facturación...
CREATE TABLE platform.tenant_modules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    module       text NOT NULL CHECK (module IN ('pos','inv','bank','fel','hr','fin','acct','crm','analytics','messaging')),
    enabled      boolean NOT NULL DEFAULT true,
    enabled_at   timestamptz NOT NULL DEFAULT now(),
    notes        text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, module)
);

-- Configuración propia del negocio (RNF-21: nunca dentro de la versión del proceso).
-- Ej.: caja.umbral_diferencia = 50, reportes.lote_jueves = {"dia":"thu","cubre":"mon-wed"},
--      aprobaciones.liq_pos = {"aprobador":"owner","canal":"whatsapp"}
CREATE TABLE platform.tenant_configs (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    module       text NOT NULL,
    key          text NOT NULL,
    value        jsonb NOT NULL,
    description  text,
    valid_from   date NOT NULL DEFAULT CURRENT_DATE,
    valid_to     date,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, module, key, valid_from),
    CHECK (valid_to IS NULL OR valid_to >= valid_from)
);

-- Reglas de atribución de fecha de negocio (ej. kardex N+1).
CREATE TABLE platform.date_attribution_rules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    domain              text NOT NULL CHECK (domain IN ('inv.movements','inv.counts','pos.shift_closings','bank.card_settlements','fel.documents')),
    source_system       text,
    location_external_id text,                    -- ej. id de sucursal del sistema de inventario (NULL = todas)
    offset_days         integer NOT NULL DEFAULT 0, -- -1: el filtro N corresponde a la noche N-1
    carry_forward_empty boolean NOT NULL DEFAULT false, -- si el filtro sale vacío, el consumo pasa al siguiente conteo
    description         text NOT NULL,
    valid_from          date NOT NULL DEFAULT DATE '2000-01-01',
    valid_to            date,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id)
);

-- Conectores por negocio (POS, inventario, banco, SAT, gateway de WhatsApp, hojas de cálculo, app de finanzas)
CREATE TABLE platform.connectors (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id          uuid,
    connector_type     text NOT NULL CHECK (connector_type IN ('pos','inventory','bank','fel','messaging','sheets','finance_app','biometric','other')),
    provider           text NOT NULL,          -- 'pos','inventario','banco','fel','gateway_whatsapp','whatsapp_cloud','hoja_calculo','app_finanzas'
    name               text NOT NULL,
    extraction_method  text NOT NULL CHECK (extraction_method IN ('api','scheduled_export','file_upload','web_automation','photo_ocr','webhook','manual')),
    vault_secret_ref   text,                   -- referencia a la bóveda; JAMÁS el secreto
    config             jsonb NOT NULL DEFAULT '{}'::jsonb,
    status             text NOT NULL DEFAULT 'active'
                       CHECK (status IN ('active','needs_human','error','disabled')),
    needs_human_reason text,                   -- 'login_2fa','session_expired','whatsapp_unlinked_401'...
    last_success_at    timestamptz,
    last_error_at      timestamptz,
    last_error         text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    UNIQUE (tenant_id, provider, name)
);

CREATE TABLE platform.connector_sync_runs (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    connector_id      uuid NOT NULL,
    started_at        timestamptz NOT NULL DEFAULT now(),
    finished_at       timestamptz,
    period_from       date,
    period_to         date,
    status            text NOT NULL DEFAULT 'running'
                      CHECK (status IN ('running','success','partial','failed','needs_human')),
    records_received  integer NOT NULL DEFAULT 0,
    records_inserted  integer NOT NULL DEFAULT 0,
    records_updated   integer NOT NULL DEFAULT 0,
    records_skipped   integer NOT NULL DEFAULT 0,
    error             text,
    triggered_by      text,                    -- 'routine','agent','user','webhook'
    process_version   text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, connector_id) REFERENCES platform.connectors (tenant_id, id),
    CHECK (finished_at IS NULL OR finished_at >= started_at)
);
CREATE INDEX connector_sync_runs_recent_idx ON platform.connector_sync_runs (tenant_id, connector_id, started_at DESC);

-- Capa cruda: todo lo extraído se guarda tal cual (RNF-04, RNF-05)
CREATE TABLE platform.raw_ingestions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    connector_id     uuid,
    sync_run_id      uuid,
    source_system    text NOT NULL,            -- 'pos','inventario','banco','fel','whatsapp','hoja_calculo','app_finanzas'
    entity_type      text NOT NULL,            -- 'shift_closing','kardex_row','bank_movement','dte','photo'...
    source_ref       text,                     -- id en el origen (idtransaccion, UUID DTE, ref banco...)
    payload          jsonb,
    file_uri         text,                     -- storage://raw/<tenant>/<yyyy>/<archivo>
    file_mime        text,
    content_hash     text NOT NULL CHECK (content_hash ~ '^[0-9a-f]{64}$'),  -- sha256
    received_at      timestamptz NOT NULL DEFAULT now(),
    status           text NOT NULL DEFAULT 'pending'
                     CHECK (status IN ('pending','normalized','error','ignored','duplicate')),
    mapping_version  text,
    normalized_at    timestamptz,
    error            text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, connector_id) REFERENCES platform.connectors (tenant_id, id),
    FOREIGN KEY (tenant_id, sync_run_id)  REFERENCES platform.connector_sync_runs (tenant_id, id),
    UNIQUE (tenant_id, source_system, entity_type, content_hash),
    CHECK (payload IS NOT NULL OR file_uri IS NOT NULL)
);
CREATE INDEX raw_ingestions_pending_idx ON platform.raw_ingestions (tenant_id, status, received_at) WHERE status IN ('pending','error');
CREATE INDEX raw_ingestions_ref_idx ON platform.raw_ingestions (tenant_id, source_system, source_ref);

-- Catálogo central de procesos versionados ("manual operativo" vía MCP, 4.i / 4.j)
-- scope='core' -> tenant_id NULL, visible para todos; scope='tenant' -> privado.
CREATE TABLE platform.process_catalog (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       uuid REFERENCES platform.tenants (id),
    scope           text NOT NULL CHECK (scope IN ('core','tenant')),
    area            text NOT NULL CHECK (area IN ('caja','inventario','bancos','facturacion','analitica','mensajeria','planilla','contabilidad','orquestador','extension')),
    process_key     text NOT NULL,             -- 'caja.cierre_turno', 'inventario.consumo_diario'
    version         core.semver NOT NULL,      -- v1.0, v1.1, v2.0
    title           text NOT NULL,
    content_md      text NOT NULL,             -- procedimiento que el agente carga con get_process()
    content_sha256  text GENERATED ALWAYS AS (encode(extensions.digest(content_md, 'sha256'), 'hex')) STORED,
    config_schema   jsonb,                     -- JSON Schema de la configuración que requiere
    changelog       text,
    is_breaking     boolean NOT NULL DEFAULT false,
    status          text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','released','deprecated')),
    owner           text,                      -- responsable (extensiones, 4.j)
    created_by      text,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    CHECK ((scope = 'core' AND tenant_id IS NULL) OR (scope = 'tenant' AND tenant_id IS NOT NULL))
);
CREATE UNIQUE INDEX process_catalog_core_uq   ON platform.process_catalog (process_key, version) WHERE scope = 'core';
CREATE UNIQUE INDEX process_catalog_tenant_uq ON platform.process_catalog (tenant_id, process_key, version) WHERE scope = 'tenant';

-- Puntero canal -> versión por proceso (canary = clientes de prueba, stable = resto). Global.
CREATE TABLE platform.process_releases (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    channel           text NOT NULL CHECK (channel IN ('canary','stable')),
    process_key       text NOT NULL,
    version           core.semver NOT NULL,
    previous_version  core.semver,             -- para reversión inmediata (RF-25)
    promoted_at       timestamptz NOT NULL DEFAULT now(),
    promoted_by       text NOT NULL,
    notes             text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (channel, process_key)
);

-- Versión congelada por tenant (canal 'pinned') o activación de procesos privados.
CREATE TABLE platform.tenant_process_pins (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    process_key     text NOT NULL,
    pinned_version  core.semver NOT NULL,
    reason          text,
    pinned_until    date,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, process_key)
);

-- Llaves de agente con mínimo privilegio (RF-28). Solo se guarda el hash.
CREATE TABLE platform.tenant_agents (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    name              text NOT NULL,           -- 'Plataforma (admin)', 'Reservas'
    agent_kind        text NOT NULL CHECK (agent_kind IN ('admin','module','public','custom','orchestrator')),
    grok_account_ref  text,                    -- referencia a la cuenta de agentes del cliente (Opción A)
    api_key_prefix    text NOT NULL,           -- primeros caracteres visibles
    api_key_hash      text NOT NULL,           -- sha256/argon2 de la llave
    allowed_modules   text[] NOT NULL DEFAULT '{}',   -- {'pos','inv'} o {'*'}
    scopes            text[] NOT NULL DEFAULT '{}',   -- {'pos:read','pos:write','approvals:create'}
    channel           text,                    -- 'whatsapp:+502...'
    status            text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','revoked')),
    last_used_at      timestamptz,
    expires_at        timestamptz,
    revoked_at        timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (api_key_prefix),
    CHECK (agent_kind <> 'public' OR NOT (allowed_modules && ARRAY['pos','bank','fel','fin','hr','acct','*']))  -- RNF-23
);

-- Ejecuciones de agentes/rutinas: trazabilidad de versión y costo por tenant (RF-26, RNF-08)
CREATE TABLE platform.agent_runs (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    agent_id          uuid,
    process_key       text,
    process_version   text,                    -- 'caja.cierre_turno@v1.3'
    trigger           text NOT NULL CHECK (trigger IN ('routine','chat','whatsapp','event','manual')),
    started_at        timestamptz NOT NULL DEFAULT now(),
    finished_at       timestamptz,
    status            text NOT NULL DEFAULT 'running' CHECK (status IN ('running','success','failed','partial','cancelled')),
    tokens_input      bigint,
    tokens_output     bigint,
    cost_usd          numeric(12,4),
    summary           text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, agent_id) REFERENCES platform.tenant_agents (tenant_id, id)
);
CREATE INDEX agent_runs_recent_idx ON platform.agent_runs (tenant_id, started_at DESC);

-- Bandeja de aprobaciones humanas (RF-12, RNF-10): mover dinero, envíos, pase de LIQ a caja
CREATE TABLE platform.approval_requests (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    requested_by_agent_id uuid,
    action_type        text NOT NULL CHECK (action_type IN ('post_card_settlement','move_money','pay_bill','send_external_message','post_transaction','close_period','payroll_payment','data_correction','post_journal_entry','file_tax_return','petty_cash_replenishment','petty_cash_adjustment','partner_capital_movement','partner_loan','profit_distribution','hr_employee_movement','hr_leave','hr_compensation_change','crm_quote_discount','crm_staff_payout','crm_customer_refund','other')),
    entity_schema      text,
    entity_table       text,
    entity_id          uuid,
    summary            text NOT NULL,          -- texto que ve el aprobador por WhatsApp
    payload            jsonb NOT NULL DEFAULT '{}'::jsonb,
    amount             core.money,
    currency           core.currency_code DEFAULT 'GTQ',
    status             text NOT NULL DEFAULT 'pending'
                       CHECK (status IN ('pending','approved','rejected','expired','executed','cancelled')),
    channel            text DEFAULT 'whatsapp',
    approver_user_id   uuid,
    requested_at       timestamptz NOT NULL DEFAULT now(),
    expires_at         timestamptz,
    responded_at       timestamptz,
    executed_at        timestamptz,
    response_note      text,
    process_version    text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, requested_by_agent_id) REFERENCES platform.tenant_agents (tenant_id, id),
    FOREIGN KEY (tenant_id, approver_user_id) REFERENCES platform.app_users (tenant_id, id),
    CHECK (status = 'pending' OR responded_at IS NOT NULL OR status IN ('expired','cancelled'))
);
CREATE INDEX approval_requests_pending_idx ON platform.approval_requests (tenant_id, status, requested_at) WHERE status = 'pending';

-- Bitácora inmutable (RNF-03). Se llena por trigger genérico; no admite UPDATE/DELETE.
CREATE TABLE platform.audit_log (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tenant_id        uuid NOT NULL REFERENCES platform.tenants (id),
    occurred_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
    actor_type       text NOT NULL DEFAULT 'system' CHECK (actor_type IN ('agent','user','system','connector','admin')),
    actor_id         text,
    action           text NOT NULL,            -- INSERT/UPDATE/DELETE/APPROVE/LOGIN_REQUIRED...
    schema_name      text,
    table_name       text,
    record_id        uuid,
    old_data         jsonb,
    new_data         jsonb,
    changed_fields   text[],
    source           text,                     -- 'mcp:caja.registrar_cierre', 'ingest:banco'
    process_version  text,                     -- RF-26
    request_id       text
);
CREATE INDEX audit_log_tenant_time_idx ON platform.audit_log (tenant_id, occurred_at DESC);
CREATE INDEX audit_log_record_idx ON platform.audit_log (tenant_id, table_name, record_id);

-- Problemas de calidad y datos faltantes (reemplaza la pestaña "Pendientes"; RF-11, RNF-09)
CREATE TABLE platform.data_quality_issues (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    domain           text NOT NULL CHECK (domain IN ('pos','inv','bank','fel','hr','fin','crm','platform')),
    issue_type       text NOT NULL CHECK (issue_type IN (
                       'missing_data','cost_outlier','cost_zero_or_min','missing_category',
                       'cash_difference','unmatched_settlement','unclassified_movement',
                       'duplicate_suspected','negative_stock','fel_pos_mismatch','connector_down','other')),
    severity         text NOT NULL DEFAULT 'medium' CHECK (severity IN ('low','medium','high','critical')),
    business_date    date,
    entity_schema    text,
    entity_table     text,
    entity_id        uuid,
    field_name       text,                     -- ej. 'costo_total_inventario', 'venta_total'
    detail           text NOT NULL,            -- ej. 'sin filas del sistema de inventario filtro=2026-01-03 noche=2026-01-02'
    detected_at      timestamptz NOT NULL DEFAULT now(),
    status           text NOT NULL DEFAULT 'open' CHECK (status IN ('open','acknowledged','resolved','ignored')),
    resolved_at      timestamptz,
    resolved_by      text,
    process_version  text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id)
);
CREATE INDEX dq_open_idx ON platform.data_quality_issues (tenant_id, status, domain, business_date) WHERE status IN ('open','acknowledged');
