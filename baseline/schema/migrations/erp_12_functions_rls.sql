-- =============================================================================
-- FUNCIONES DE APOYO
-- =============================================================================

CREATE OR REPLACE FUNCTION platform.fn_set_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;

-- Auditoría genérica: escribe en platform.audit_log con actor y process_version
-- tomados del contexto de sesión que fija el servidor API/MCP.
CREATE OR REPLACE FUNCTION platform.fn_audit()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, platform AS $$
DECLARE
  v_old     jsonb;
  v_new     jsonb;
  v_tenant  uuid;
  v_id      uuid;
  v_changed text[];
BEGIN
  IF TG_OP IN ('UPDATE','DELETE') THEN v_old := to_jsonb(OLD); END IF;
  IF TG_OP IN ('INSERT','UPDATE') THEN v_new := to_jsonb(NEW); END IF;

  v_id := COALESCE(v_new ->> 'id', v_old ->> 'id')::uuid;
  IF TG_TABLE_SCHEMA = 'platform' AND TG_TABLE_NAME = 'tenants' THEN
    v_tenant := v_id;
  ELSE
    v_tenant := COALESCE(v_new ->> 'tenant_id', v_old ->> 'tenant_id')::uuid;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    SELECT array_agg(n.key ORDER BY n.key) INTO v_changed
      FROM jsonb_each(v_new) n
     WHERE n.value IS DISTINCT FROM (v_old -> n.key)
       AND n.key <> 'updated_at';
    IF v_changed IS NULL THEN
      RETURN NEW;                       -- nada cambió realmente
    END IF;
  END IF;

  INSERT INTO platform.audit_log
    (tenant_id, actor_type, actor_id, action, schema_name, table_name, record_id,
     old_data, new_data, changed_fields, source, process_version, request_id)
  VALUES
    (v_tenant,
     COALESCE(NULLIF(current_setting('app.actor_type', true), ''), 'system'),
     NULLIF(current_setting('app.actor_id', true), ''),
     TG_OP, TG_TABLE_SCHEMA, TG_TABLE_NAME, v_id,
     v_old, v_new, v_changed,
     NULLIF(current_setting('app.source', true), ''),
     NULLIF(current_setting('app.process_version', true), ''),
     NULLIF(current_setting('app.request_id', true), ''));

  RETURN COALESCE(NEW, OLD);
END $$;

-- La bitácora no se modifica ni se borra (RNF-03)
CREATE OR REPLACE FUNCTION platform.fn_audit_log_immutable()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'platform.audit_log es de solo inserción (operación % no permitida)', TG_OP
    USING ERRCODE = 'insufficient_privilege';
END $$;

CREATE TRIGGER trg_audit_log_immutable
  BEFORE UPDATE OR DELETE ON platform.audit_log
  FOR EACH ROW EXECUTE FUNCTION platform.fn_audit_log_immutable();
CREATE TRIGGER trg_audit_log_no_truncate
  BEFORE TRUNCATE ON platform.audit_log
  FOR EACH STATEMENT EXECUTE FUNCTION platform.fn_audit_log_immutable();

-- Día de negocio de un timestamp según zona y hora de corte de la sucursal
-- (ej. una venta a las 01:30 del sábado pertenece al viernes si el corte es 06:00).
CREATE OR REPLACE FUNCTION platform.business_date_for(p_ts timestamptz, p_branch_id uuid)
RETURNS date LANGUAGE sql STABLE AS $$
  SELECT ((p_ts AT TIME ZONE COALESCE(b.timezone, t.timezone))
          - (b.business_day_cutoff - time '00:00'))::date
    FROM platform.branches b
    JOIN platform.tenants  t ON t.id = b.tenant_id
   WHERE b.id = p_branch_id
$$;

-- Atribución de fecha de negocio para kardex: noche N = fecha de filtro + offset
-- (ej. offset -1, es decir, el filtro N+1 trae la noche N).
CREATE OR REPLACE FUNCTION inv.attributed_business_date(p_filter_date date, p_location_external_id text DEFAULT NULL)
RETURNS date LANGUAGE sql STABLE AS $$
  SELECT p_filter_date + COALESCE((
           SELECT r.offset_days
             FROM platform.date_attribution_rules r
            WHERE r.tenant_id = platform.current_tenant_id()
              AND r.domain = 'inv.movements'
              AND (r.location_external_id IS NULL OR r.location_external_id = p_location_external_id)
              AND p_filter_date >= r.valid_from
              AND (r.valid_to IS NULL OR p_filter_date <= r.valid_to)
            ORDER BY (r.location_external_id IS NOT NULL) DESC, r.valid_from DESC
            LIMIT 1), 0)
$$;

-- get_process(): procedimiento vigente para el tenant actual (RF-23/24/27).
-- Prioridad: proceso privado del tenant > versión fijada (pinned) > canal del tenant.
CREATE OR REPLACE FUNCTION platform.get_process(p_process_key text)
RETURNS TABLE (process_key text, version text, scope text, title text, content_md text, content_sha256 text)
LANGUAGE sql STABLE AS $$
  WITH t AS (
    SELECT id, release_channel FROM platform.tenants WHERE id = platform.current_tenant_id()
  ), wanted AS (
    SELECT COALESCE(
             (SELECT p.pinned_version FROM platform.tenant_process_pins p, t
               WHERE p.tenant_id = t.id AND p.process_key = p_process_key
                 AND (p.pinned_until IS NULL OR p.pinned_until >= CURRENT_DATE)),
             (SELECT r.version FROM platform.process_releases r, t
               WHERE r.process_key = p_process_key
                 AND r.channel = CASE WHEN t.release_channel = 'canary' THEN 'canary' ELSE 'stable' END),
             (SELECT r.version FROM platform.process_releases r
               WHERE r.process_key = p_process_key AND r.channel = 'stable')
           )::text AS version
  )
  SELECT c.process_key, c.version::text, c.scope, c.title, c.content_md, c.content_sha256
    FROM platform.process_catalog c, wanted w
   WHERE c.process_key = p_process_key
     AND c.status = 'released'
     AND (   (c.scope = 'tenant' AND c.tenant_id = platform.current_tenant_id())
          OR (c.scope = 'core'   AND c.version = w.version))
   ORDER BY (c.scope = 'tenant') DESC, c.created_at DESC
   LIMIT 1
$$;

-- get_tenant_config(): configuración vigente del tenant como un solo JSON
CREATE OR REPLACE FUNCTION platform.get_tenant_config(p_module text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_object_agg(module || '.' || key, value), '{}'::jsonb)
    FROM (
      SELECT DISTINCT ON (module, key) module, key, value
        FROM platform.tenant_configs
       WHERE tenant_id = platform.current_tenant_id()
         AND (p_module IS NULL OR module = p_module)
         AND valid_from <= CURRENT_DATE
         AND (valid_to IS NULL OR valid_to >= CURRENT_DATE)
       ORDER BY module, key, valid_from DESC
    ) c
$$;

-- Cálculo estándar del hash de idempotencia que usan los normalizadores
CREATE OR REPLACE FUNCTION platform.content_hash(p jsonb)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT encode(extensions.digest(p::text, 'sha256'), 'hex')
$$;

-- =============================================================================
-- APLICACIÓN GENÉRICA: RLS, updated_at, idempotencia, trazabilidad cruda, auditoría
-- Se recorre cada tabla con columna tenant_id en los esquemas de negocio.
-- =============================================================================
DO $$
DECLARE
  r              record;
  v_module       boolean;
  v_audit_skip   text[] := ARRAY[
    'platform.audit_log','platform.raw_ingestions','platform.connector_sync_runs',
    'platform.agent_runs','inv.movements','pos.sale_lines','pos.sale_payments',
    'hr.attendance_punches','fel.document_lines','inv.product_cost_history','inv.stock_levels',
    'acct.entry_sequences','pos.sale_line_modifiers','pos.kitchen_ticket_lines',
    -- clima laboral: sin bitácora para no ligar respuestas anónimas con el actor que las envía
    'hr.climate_responses','hr.climate_response_answers'];
BEGIN
  FOR r IN
    SELECT c.table_schema, c.table_name
      FROM information_schema.columns c
      JOIN information_schema.tables t
        ON t.table_schema = c.table_schema AND t.table_name = c.table_name
     WHERE c.column_name = 'tenant_id'
       AND t.table_type = 'BASE TABLE'
       AND c.table_schema IN ('platform','core','hr','fin','bank','pos','fel','inv','acct','crm')
       AND (c.table_schema, c.table_name) NOT IN (('platform','process_catalog'), ('platform','audit_log'))
     ORDER BY 1, 2
  LOOP
    -- 1) RLS por tenant (forzado también para el dueño de la tabla)
    EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY', r.table_schema, r.table_name);
    EXECUTE format('ALTER TABLE %I.%I FORCE ROW LEVEL SECURITY', r.table_schema, r.table_name);
    EXECUTE format($p$CREATE POLICY tenant_isolation ON %I.%I
                     USING (tenant_id = platform.current_tenant_id())
                     WITH CHECK (tenant_id = platform.current_tenant_id())$p$,
                   r.table_schema, r.table_name);

    -- 2) Acceso por módulo (restrictiva): un agente de reservas no ve caja/bancos/SAT
    v_module := r.table_schema IN ('pos','inv','bank','fel','hr','fin','acct','crm');
    IF v_module THEN
      EXECUTE format($p$CREATE POLICY module_access ON %I.%I AS RESTRICTIVE
                       USING (platform.has_module_access(%L))
                       WITH CHECK (platform.has_module_access(%L))$p$,
                     r.table_schema, r.table_name, r.table_schema, r.table_schema);
    END IF;

    -- 3) updated_at automático
    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema = r.table_schema AND table_name = r.table_name
                  AND column_name = 'updated_at') THEN
      EXECUTE format('CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON %I.%I
                      FOR EACH ROW EXECUTE FUNCTION platform.fn_set_updated_at()',
                     r.table_schema, r.table_name);
    END IF;

    -- 4) Idempotencia por origen: (tenant_id, source_system, external_id)
    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema = r.table_schema AND table_name = r.table_name
                  AND column_name = 'external_id') THEN
      EXECUTE format('CREATE UNIQUE INDEX %I ON %I.%I (tenant_id, source_system, external_id)
                      WHERE external_id IS NOT NULL',
                     r.table_name || '_src_ext_uq', r.table_schema, r.table_name);
    END IF;

    -- 5) Trazabilidad a la capa cruda (RNF-04)
    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema = r.table_schema AND table_name = r.table_name
                  AND column_name = 'raw_ingestion_id') THEN
      EXECUTE format('ALTER TABLE %I.%I ADD CONSTRAINT %I
                      FOREIGN KEY (tenant_id, raw_ingestion_id)
                      REFERENCES platform.raw_ingestions (tenant_id, id)',
                     r.table_schema, r.table_name, r.table_name || '_raw_fk');
      EXECUTE format('CREATE INDEX %I ON %I.%I (tenant_id, raw_ingestion_id) WHERE raw_ingestion_id IS NOT NULL',
                     r.table_name || '_raw_idx', r.table_schema, r.table_name);
    END IF;

    -- 6) Auditoría (se omiten tablas de alto volumen que ya son trazables a raw)
    IF NOT (r.table_schema || '.' || r.table_name) = ANY (v_audit_skip) THEN
      EXECUTE format('CREATE TRIGGER trg_audit AFTER INSERT OR UPDATE OR DELETE ON %I.%I
                      FOR EACH ROW EXECUTE FUNCTION platform.fn_audit()',
                     r.table_schema, r.table_name);
    END IF;
  END LOOP;
END $$;

-- tenants: cada sesión solo ve su propio negocio
ALTER TABLE platform.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform.tenants FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_self ON platform.tenants
  USING (id = platform.current_tenant_id())
  WITH CHECK (id = platform.current_tenant_id());
CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON platform.tenants
  FOR EACH ROW EXECUTE FUNCTION platform.fn_set_updated_at();
CREATE TRIGGER trg_audit AFTER INSERT OR UPDATE OR DELETE ON platform.tenants
  FOR EACH ROW EXECUTE FUNCTION platform.fn_audit();

-- process_catalog: núcleo visible para todos, procesos privados solo para su tenant;
-- solo erp_admin escribe.
ALTER TABLE platform.process_catalog ENABLE ROW LEVEL SECURITY;
CREATE POLICY catalog_read ON platform.process_catalog FOR SELECT
  USING (scope = 'core' OR tenant_id = platform.current_tenant_id());
CREATE POLICY catalog_admin_write ON platform.process_catalog FOR ALL TO erp_admin
  USING (true) WITH CHECK (true);
CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON platform.process_catalog
  FOR EACH ROW EXECUTE FUNCTION platform.fn_set_updated_at();
CREATE TRIGGER trg_set_updated_at BEFORE UPDATE ON platform.process_releases
  FOR EACH ROW EXECUTE FUNCTION platform.fn_set_updated_at();

-- audit_log: lectura por tenant; inserción solo vía fn_audit (SECURITY DEFINER).
ALTER TABLE platform.audit_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY audit_read ON platform.audit_log FOR SELECT
  USING (tenant_id = platform.current_tenant_id());
