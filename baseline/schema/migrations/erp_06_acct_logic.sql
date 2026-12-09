-- =============================================================================
-- ACCT – REGLAS EN LA BASE DE DATOS (triggers y funciones)
-- Códigos de error propios (SQLSTATE) para que el servidor API/MCP y los
-- agentes puedan explicar el rechazo:
--   GL001 póliza descuadrada (Debe <> Haber) o con menos de 2 líneas
--   GL002 periodo inexistente, cerrado o bloqueado / fecha fuera de periodo
--   GL003 póliza contabilizada o reversada: inmutable (se corrige con reversión)
--   GL004 cuenta de mayor / inactiva / sin acceso: no recibe movimientos
--   GL005 no se puede cerrar el periodo: hay pólizas en borrador
--   GL006 ajuste manual de un agente sin aprobación humana
--   GL007 regla de contabilización inexistente o incompleta
-- =============================================================================

-- Tasas legales por defecto (Guatemala). Son valores de referencia que el negocio
-- puede sobreescribir en acct.statutory_rates; validar con el contador.
CREATE OR REPLACE FUNCTION acct.gt_default_rate(p_code text)
RETURNS numeric LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_code
    WHEN 'iva_general'               THEN 12
    WHEN 'iva_pequeno_contribuyente' THEN 5
    WHEN 'isr_utilidades'            THEN 25
    WHEN 'isr_simplificado_tramo1'   THEN 5      -- hasta Q30,000 mensuales
    WHEN 'isr_simplificado_tramo2'   THEN 7      -- excedente
    WHEN 'iso'                       THEN 1
    WHEN 'isr_dividendos'            THEN 5      -- v2.2: retención sobre dividendos y utilidades distribuidas
    WHEN 'reserva_legal'             THEN 5      -- v2.2: % mínimo de la utilidad neta anual para reserva legal (S.A.)
    WHEN 'igss_laboral'              THEN 4.83
    WHEN 'igss_patronal'             THEN 10.67
    WHEN 'irtra'                     THEN 1
    WHEN 'intecap'                   THEN 1
    WHEN 'prov_aguinaldo'            THEN 8.33
    WHEN 'prov_bono14'               THEN 8.33
    WHEN 'prov_vacaciones'           THEN 4.17
    WHEN 'prov_indemnizacion'        THEN 9.72
    WHEN 'dep_edificios'             THEN 5
    WHEN 'dep_mejoras_local_arrendado' THEN 5
    WHEN 'dep_mobiliario_equipo'     THEN 20
    WHEN 'dep_equipo_cocina_bar'     THEN 20
    WHEN 'dep_vehiculos'             THEN 20
    WHEN 'dep_equipo_computo'        THEN 33.33
    WHEN 'dep_herramientas'          THEN 25
    WHEN 'dep_gastos_organizacion'   THEN 10
    WHEN 'dep_otros'                 THEN 10
  END
$$;

-- Tasa vigente para el negocio actual (tabla del negocio > valor legal por defecto)
CREATE OR REPLACE FUNCTION acct.statutory_rate(p_code text, p_date date DEFAULT CURRENT_DATE)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT COALESCE(
    (SELECT r.rate_pct FROM acct.statutory_rates r
      WHERE r.tenant_id = platform.current_tenant_id() AND r.rate_code = p_code
        AND r.valid_from <= p_date AND (r.valid_to IS NULL OR r.valid_to >= p_date)
      ORDER BY r.valid_from DESC LIMIT 1),
    acct.gt_default_rate(p_code))
$$;

-- Carga las tasas de referencia en el negocio actual (idempotente)
CREATE OR REPLACE FUNCTION acct.seed_guatemala_rates(p_valid_from date DEFAULT DATE '2013-01-01')
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  INSERT INTO acct.statutory_rates (tenant_id, rate_code, category, rate_pct, threshold_amount, valid_from, legal_basis)
  SELECT platform.current_tenant_id(), c.code, c.cat, acct.gt_default_rate(c.code), c.thr, p_valid_from, c.basis
    FROM (VALUES
      ('iva_general','tax',NULL::numeric,'Decreto 27-92 (Ley del IVA)'),
      ('iva_pequeno_contribuyente','tax',NULL,'Decreto 27-92, régimen de pequeño contribuyente'),
      ('isr_utilidades','tax',NULL,'Decreto 10-2012 (Ley de Actualización Tributaria)'),
      ('isr_simplificado_tramo1','tax',30000,'Decreto 10-2012, régimen opcional simplificado'),
      ('isr_simplificado_tramo2','tax',NULL,'Decreto 10-2012, régimen opcional simplificado'),
      ('iso','tax',NULL,'Decreto 73-2008 (Ley del ISO)'),
      ('isr_dividendos','tax',NULL,'Decreto 10-2012 (Ley de Actualización Tributaria), retención sobre dividendos'),
      ('reserva_legal','other',NULL,'Código de Comercio de Guatemala, reserva legal (validar con el contador)'),
      ('igss_laboral','payroll',NULL,'IGSS'),('igss_patronal','payroll',NULL,'IGSS'),
      ('irtra','payroll',NULL,'IRTRA'),('intecap','payroll',NULL,'INTECAP'),
      ('prov_aguinaldo','labor_provision',NULL,'Decreto 76-78'),
      ('prov_bono14','labor_provision',NULL,'Decreto 42-92'),
      ('prov_vacaciones','labor_provision',NULL,'Código de Trabajo art. 130'),
      ('prov_indemnizacion','labor_provision',NULL,'Código de Trabajo art. 82'),
      ('dep_edificios','depreciation',NULL,'Decreto 10-2012 art. 28'),
      ('dep_mejoras_local_arrendado','depreciation',NULL,'Decreto 10-2012 art. 28 (o plazo del arrendamiento)'),
      ('dep_mobiliario_equipo','depreciation',NULL,'Decreto 10-2012 art. 28'),
      ('dep_equipo_cocina_bar','depreciation',NULL,'Decreto 10-2012 art. 28'),
      ('dep_vehiculos','depreciation',NULL,'Decreto 10-2012 art. 28'),
      ('dep_equipo_computo','depreciation',NULL,'Decreto 10-2012 art. 28'),
      ('dep_herramientas','depreciation',NULL,'Decreto 10-2012 art. 28'),
      ('dep_gastos_organizacion','depreciation',NULL,'Decreto 10-2012'),
      ('dep_otros','depreciation',NULL,'Decreto 10-2012 art. 28')
    ) AS c(code, cat, thr, basis)
  ON CONFLICT (tenant_id, rate_code, valid_from) DO NOTHING;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- fin.accounts: naturaleza por defecto según la clase de cuenta
CREATE OR REPLACE FUNCTION acct.fn_account_defaults()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.normal_balance IS NULL THEN
    NEW.normal_balance := CASE WHEN NEW.account_class IN ('asset','expense','cogs','transfer') THEN 'debit' ELSE 'credit' END;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_account_defaults BEFORE INSERT OR UPDATE OF account_class, normal_balance ON fin.accounts
  FOR EACH ROW EXECUTE FUNCTION acct.fn_account_defaults();

-- Crea el ejercicio (calendario) y sus 12 periodos mensuales para el negocio actual
CREATE OR REPLACE FUNCTION acct.open_fiscal_year(p_year integer, p_retained_earnings_account uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v_fy uuid; v_t uuid := platform.current_tenant_id(); m integer;
BEGIN
  INSERT INTO acct.fiscal_years (tenant_id, year_code, start_date, end_date, retained_earnings_account_id)
  VALUES (v_t, p_year::text, make_date(p_year,1,1), make_date(p_year,12,31), p_retained_earnings_account)
  RETURNING id INTO v_fy;
  FOR m IN 1..12 LOOP
    INSERT INTO acct.fiscal_periods (tenant_id, fiscal_year_id, period_no, start_date, end_date)
    VALUES (v_t, v_fy, m, make_date(p_year,m,1), (make_date(p_year,m,1) + interval '1 month - 1 day')::date);
  END LOOP;
  RETURN v_fy;
END $$;

-- ---------------------------------------------------------------------------
-- Guardián de pólizas: periodo, inmutabilidad, partida doble, correlativo
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.fn_journal_entry_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  v_period  acct.fiscal_periods%ROWTYPE;
  v_year    text;
  v_lines   integer;
  v_dr      numeric; v_cr numeric; v_dr_o numeric; v_cr_o numeric;
  v_num     integer;
  v_appr    text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN
      RAISE EXCEPTION 'La póliza % está %; no se borra, se reversa con acct.reverse_entry()', OLD.id, OLD.status
        USING ERRCODE = 'GL003';
    END IF;
    SELECT p.status INTO v_period.status FROM acct.fiscal_periods p
     WHERE p.tenant_id = OLD.tenant_id AND p.id = OLD.fiscal_period_id;
    IF v_period.status IN ('closed','locked') THEN
      RAISE EXCEPTION 'Periodo % (%): no se pueden borrar pólizas', OLD.fiscal_period_id, v_period.status USING ERRCODE = 'GL002';
    END IF;
    RETURN OLD;
  END IF;

  -- Reglas para pólizas ya contabilizadas (se evalúan antes que el periodo:
  -- una póliza de un periodo cerrado sí puede marcarse 'reversed' por una reversión en periodo abierto)
  IF TG_OP = 'UPDATE' AND OLD.status = 'reversed' THEN
    RAISE EXCEPTION 'La póliza % está reversada y es inmutable', OLD.id USING ERRCODE = 'GL003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'posted' THEN
    IF NEW.status = 'reversed'
       AND (to_jsonb(NEW) - ARRAY['status','updated_at','reversed_at','reversed_by_entry_id'])
         = (to_jsonb(OLD) - ARRAY['status','updated_at','reversed_at','reversed_by_entry_id'])
       AND NEW.reversed_by_entry_id IS NOT NULL THEN
      NEW.reversed_at := COALESCE(NEW.reversed_at, now());
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'La póliza % ya está contabilizada: no se modifica, se reversa con acct.reverse_entry()', OLD.id
      USING ERRCODE = 'GL003';
  END IF;

  -- Resolver periodo por fecha
  IF NEW.fiscal_period_id IS NULL THEN
    SELECT p.id INTO NEW.fiscal_period_id FROM acct.fiscal_periods p
     WHERE p.tenant_id = NEW.tenant_id AND NEW.entry_date BETWEEN p.start_date AND p.end_date;
    IF NEW.fiscal_period_id IS NULL THEN
      RAISE EXCEPTION 'No existe periodo contable para la fecha %', NEW.entry_date USING ERRCODE = 'GL002';
    END IF;
  END IF;
  SELECT * INTO v_period FROM acct.fiscal_periods p WHERE p.tenant_id = NEW.tenant_id AND p.id = NEW.fiscal_period_id;
  IF NEW.entry_date NOT BETWEEN v_period.start_date AND v_period.end_date THEN
    RAISE EXCEPTION 'La fecha % no pertenece al periodo % (% a %)', NEW.entry_date, v_period.period_no,
      v_period.start_date, v_period.end_date USING ERRCODE = 'GL002';
  END IF;
  SELECT y.status INTO v_year FROM acct.fiscal_years y WHERE y.tenant_id = NEW.tenant_id AND y.id = v_period.fiscal_year_id;
  IF v_period.status IN ('closed','locked') OR v_year IN ('closed','locked') THEN
    RAISE EXCEPTION 'El periodo % está % (ejercicio %): no admite pólizas', to_char(v_period.start_date,'YYYY-MM'),
      v_period.status, v_year USING ERRCODE = 'GL002';
  END IF;
  IF v_period.status = 'closing' AND NEW.entry_type NOT IN ('ajuste','cierre','depreciacion','costo_venta','planilla','reversion') THEN
    RAISE EXCEPTION 'El periodo % está en cierre: solo admite ajustes, depreciación, costo de venta, planilla y cierre',
      to_char(v_period.start_date,'YYYY-MM') USING ERRCODE = 'GL002';
  END IF;

  IF TG_OP = 'INSERT' AND NEW.status <> 'draft' THEN
    RAISE EXCEPTION 'Las pólizas se crean en borrador y se contabilizan con acct.post_entry()' USING ERRCODE = 'GL003';
  END IF;
  IF NEW.status = 'reversed' THEN
    RAISE EXCEPTION 'Solo una póliza contabilizada puede quedar reversada' USING ERRCODE = 'GL003';
  END IF;

  IF NEW.status = 'posted' THEN          -- transición draft -> posted
    SELECT count(*), COALESCE(sum(l.debit_gtq),0), COALESCE(sum(l.credit_gtq),0),
           COALESCE(sum(l.debit),0), COALESCE(sum(l.credit),0)
      INTO v_lines, v_dr, v_cr, v_dr_o, v_cr_o
      FROM acct.journal_lines l
     WHERE l.tenant_id = NEW.tenant_id AND l.journal_entry_id = NEW.id;
    IF v_lines < 2 THEN
      RAISE EXCEPTION 'Póliza % con % línea(s): la partida doble exige al menos 2', NEW.id, v_lines USING ERRCODE = 'GL001';
    END IF;
    IF v_dr <> v_cr OR v_dr = 0 THEN
      RAISE EXCEPTION 'Póliza descuadrada: Debe Q% <> Haber Q% (diferencia Q%)', v_dr, v_cr, v_dr - v_cr USING ERRCODE = 'GL001';
    END IF;
    IF v_dr_o <> v_cr_o THEN
      RAISE EXCEPTION 'Póliza descuadrada en % : Debe % <> Haber %', NEW.currency, v_dr_o, v_cr_o USING ERRCODE = 'GL001';
    END IF;
    -- Un agente no contabiliza ajustes manuales sin aprobación humana
    IF NEW.posting_rule_id IS NULL AND NEW.entry_type IN ('ajuste','apertura','cierre','diario')
       AND COALESCE(NULLIF(current_setting('app.actor_type', true), ''), 'system') = 'agent' THEN
      SELECT a.status INTO v_appr FROM platform.approval_requests a
       WHERE a.tenant_id = NEW.tenant_id AND a.id = NEW.approval_request_id;
      IF v_appr IS NULL OR v_appr NOT IN ('approved','executed') THEN
        RAISE EXCEPTION 'Póliza manual (%) de un agente requiere aprobación humana aprobada', NEW.entry_type USING ERRCODE = 'GL006';
      END IF;
    END IF;
    IF NEW.reverses_entry_id IS NOT NULL AND NOT EXISTS (
         SELECT 1 FROM acct.journal_entries o WHERE o.tenant_id = NEW.tenant_id AND o.id = NEW.reverses_entry_id AND o.status = 'posted') THEN
      RAISE EXCEPTION 'La póliza a reversar no está contabilizada' USING ERRCODE = 'GL003';
    END IF;

    INSERT INTO acct.entry_sequences AS s (tenant_id, fiscal_period_id, entry_type, last_number)
    VALUES (NEW.tenant_id, NEW.fiscal_period_id, NEW.entry_type, 1)
    ON CONFLICT (tenant_id, fiscal_period_id, entry_type) DO UPDATE SET last_number = s.last_number + 1
    RETURNING last_number INTO v_num;

    NEW.entry_number     := v_num;
    NEW.total_debit_gtq  := v_dr;
    NEW.total_credit_gtq := v_cr;
    NEW.posted_at        := now();
    NEW.posted_by        := COALESCE(NEW.posted_by, NULLIF(current_setting('app.actor_id', true), ''), current_user::text);
    NEW.process_version  := COALESCE(NEW.process_version, NULLIF(current_setting('app.process_version', true), ''));
  ELSE
    NEW.entry_number := NULL;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER trg_journal_entry_guard BEFORE INSERT OR UPDATE OR DELETE ON acct.journal_entries
  FOR EACH ROW EXECUTE FUNCTION acct.fn_journal_entry_guard();

-- Efectos posteriores a contabilizar: marcar la original como reversada y
-- pasar a 'posted' la depreciación y las provisiones ligadas a la póliza.
CREATE OR REPLACE FUNCTION acct.fn_journal_entry_after_post()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'posted' AND OLD.status = 'draft' THEN
    IF NEW.reverses_entry_id IS NOT NULL THEN
      UPDATE acct.journal_entries SET status = 'reversed', reversed_by_entry_id = NEW.id, reversed_at = now()
       WHERE tenant_id = NEW.tenant_id AND id = NEW.reverses_entry_id AND status = 'posted';
      UPDATE acct.depreciation_schedules SET status = 'cancelled'
       WHERE tenant_id = NEW.tenant_id AND journal_entry_id = NEW.reverses_entry_id AND status = 'posted';
      UPDATE acct.labor_provisions SET status = 'cancelled'
       WHERE tenant_id = NEW.tenant_id AND journal_entry_id = NEW.reverses_entry_id AND status = 'posted';
    END IF;
    UPDATE acct.depreciation_schedules SET status = 'posted'
     WHERE tenant_id = NEW.tenant_id AND journal_entry_id = NEW.id AND status = 'planned';
    UPDATE acct.labor_provisions SET status = 'posted'
     WHERE tenant_id = NEW.tenant_id AND journal_entry_id = NEW.id AND status = 'draft';
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_journal_entry_after_post AFTER UPDATE OF status ON acct.journal_entries
  FOR EACH ROW EXECUTE FUNCTION acct.fn_journal_entry_after_post();

-- ---------------------------------------------------------------------------
-- Guardián de líneas: solo en pólizas en borrador de periodos abiertos,
-- solo cuentas de detalle activas; calcula montos en GTQ.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.fn_journal_line_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  v_entry  acct.journal_entries%ROWTYPE;
  v_pstat  text;
  v_post   boolean; v_active boolean;
BEGIN
  IF TG_OP IN ('UPDATE','DELETE') THEN
    SELECT * INTO v_entry FROM acct.journal_entries e WHERE e.tenant_id = OLD.tenant_id AND e.id = OLD.journal_entry_id;
    IF NOT FOUND AND TG_OP = 'DELETE' THEN
      RETURN OLD;                         -- borrado en cascada de una póliza en borrador ya autorizada
    END IF;
    IF v_entry.status <> 'draft' THEN
      RAISE EXCEPTION 'Póliza % está %: sus líneas no se modifican ni se borran', v_entry.id, v_entry.status USING ERRCODE = 'GL003';
    END IF;
    SELECT status INTO v_pstat FROM acct.fiscal_periods WHERE tenant_id = v_entry.tenant_id AND id = v_entry.fiscal_period_id;
    IF v_pstat IN ('closed','locked') THEN
      RAISE EXCEPTION 'Periodo %: no se modifican líneas', v_pstat USING ERRCODE = 'GL002';
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  END IF;

  SELECT * INTO v_entry FROM acct.journal_entries e WHERE e.tenant_id = NEW.tenant_id AND e.id = NEW.journal_entry_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Póliza % inexistente o sin acceso', NEW.journal_entry_id USING ERRCODE = 'foreign_key_violation';
  END IF;
  IF v_entry.status <> 'draft' THEN
    RAISE EXCEPTION 'Póliza % está %: no admite líneas nuevas', v_entry.id, v_entry.status USING ERRCODE = 'GL003';
  END IF;
  SELECT status INTO v_pstat FROM acct.fiscal_periods WHERE tenant_id = v_entry.tenant_id AND id = v_entry.fiscal_period_id;
  IF v_pstat IN ('closed','locked') THEN
    RAISE EXCEPTION 'Periodo %: no admite líneas', v_pstat USING ERRCODE = 'GL002';
  END IF;

  SELECT a.allow_posting, a.is_active INTO v_post, v_active
    FROM fin.accounts a WHERE a.tenant_id = NEW.tenant_id AND a.id = NEW.account_id;
  IF v_post IS NULL THEN
    RAISE EXCEPTION 'Cuenta % inexistente o sin acceso (módulo fin)', NEW.account_id USING ERRCODE = 'GL004';
  ELSIF NOT v_post THEN
    RAISE EXCEPTION 'La cuenta % es de mayor (allow_posting = false): use una cuenta de detalle', NEW.account_id USING ERRCODE = 'GL004';
  ELSIF NOT v_active THEN
    RAISE EXCEPTION 'La cuenta % está inactiva', NEW.account_id USING ERRCODE = 'GL004';
  END IF;

  IF v_entry.currency = 'GTQ' THEN
    NEW.debit_gtq  := NEW.debit;
    NEW.credit_gtq := NEW.credit;
  ELSE
    NEW.debit_gtq  := COALESCE(NEW.debit_gtq,  round(NEW.debit  * v_entry.fx_rate, 2));
    NEW.credit_gtq := COALESCE(NEW.credit_gtq, round(NEW.credit * v_entry.fx_rate, 2));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_journal_line_guard BEFORE INSERT OR UPDATE OR DELETE ON acct.journal_lines
  FOR EACH ROW EXECUTE FUNCTION acct.fn_journal_line_guard();

-- ---------------------------------------------------------------------------
-- Periodos: bloqueado = definitivo; no se cierra con borradores pendientes
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.fn_fiscal_period_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_drafts integer;
BEGIN
  IF OLD.status = 'locked' THEN
    RAISE EXCEPTION 'El periodo % está bloqueado (declarado) y no se modifica', to_char(OLD.start_date,'YYYY-MM') USING ERRCODE = 'GL002';
  END IF;
  IF (NEW.start_date, NEW.end_date, NEW.fiscal_year_id) IS DISTINCT FROM (OLD.start_date, OLD.end_date, OLD.fiscal_year_id)
     AND EXISTS (SELECT 1 FROM acct.journal_entries e WHERE e.tenant_id = OLD.tenant_id AND e.fiscal_period_id = OLD.id) THEN
    RAISE EXCEPTION 'No se cambian las fechas de un periodo con pólizas' USING ERRCODE = 'GL002';
  END IF;
  IF NEW.status IN ('closed','locked') AND OLD.status NOT IN ('closed','locked') THEN
    SELECT count(*) INTO v_drafts FROM acct.journal_entries e
     WHERE e.tenant_id = NEW.tenant_id AND e.fiscal_period_id = NEW.id AND e.status = 'draft';
    IF v_drafts > 0 THEN
      RAISE EXCEPTION 'No se puede cerrar %: hay % póliza(s) en borrador', to_char(NEW.start_date,'YYYY-MM'), v_drafts USING ERRCODE = 'GL005';
    END IF;
    NEW.closed_at := COALESCE(NEW.closed_at, now());
    NEW.closed_by := COALESCE(NEW.closed_by, NULLIF(current_setting('app.actor_id', true), ''), current_user::text);
  ELSIF NEW.status IN ('open','closing') THEN
    NEW.closed_at := NULL;
    NEW.closed_by := NULL;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_fiscal_period_guard BEFORE UPDATE ON acct.fiscal_periods
  FOR EACH ROW EXECUTE FUNCTION acct.fn_fiscal_period_guard();

CREATE OR REPLACE FUNCTION acct.fn_fiscal_year_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status = 'locked' THEN
    RAISE EXCEPTION 'El ejercicio % está bloqueado', OLD.year_code USING ERRCODE = 'GL002';
  END IF;
  IF NEW.status IN ('closed','locked') AND EXISTS (
       SELECT 1 FROM acct.fiscal_periods p WHERE p.tenant_id = NEW.tenant_id AND p.fiscal_year_id = NEW.id
          AND p.status NOT IN ('closed','locked')) THEN
    RAISE EXCEPTION 'El ejercicio % tiene periodos abiertos', NEW.year_code USING ERRCODE = 'GL005';
  END IF;
  IF NEW.status IN ('closed','locked') THEN NEW.closed_at := COALESCE(NEW.closed_at, now()); END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_fiscal_year_guard BEFORE UPDATE ON acct.fiscal_years
  FOR EACH ROW EXECUTE FUNCTION acct.fn_fiscal_year_guard();

-- ---------------------------------------------------------------------------
-- Funciones de operación para el servidor API/MCP y los agentes
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.post_entry(p_entry_id uuid)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v_num integer;
BEGIN
  UPDATE acct.journal_entries SET status = 'posted'
   WHERE tenant_id = platform.current_tenant_id() AND id = p_entry_id AND status = 'draft'
  RETURNING entry_number INTO v_num;
  IF v_num IS NULL THEN
    RAISE EXCEPTION 'Póliza % no existe o no está en borrador', p_entry_id USING ERRCODE = 'GL003';
  END IF;
  RETURN v_num;
END $$;

-- Reversión: crea y contabiliza una póliza espejo; la original queda 'reversed'.
CREATE OR REPLACE FUNCTION acct.reverse_entry(p_entry_id uuid, p_date date, p_reason text)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE o acct.journal_entries%ROWTYPE; v_new uuid;
BEGIN
  SELECT * INTO o FROM acct.journal_entries WHERE tenant_id = platform.current_tenant_id() AND id = p_entry_id;
  IF NOT FOUND OR o.status <> 'posted' THEN
    RAISE EXCEPTION 'Solo se reversan pólizas contabilizadas' USING ERRCODE = 'GL003';
  END IF;
  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description, currency, fx_rate,
         reverses_entry_id, source_table, source_id, posting_rule_id, fin_transaction_id, fel_document_id,
         shift_closing_id, card_settlement_id, bank_movement_id, payroll_run_id, inv_count_id, approval_request_id)
  VALUES (o.tenant_id, 'reversion', p_date, 'Reversión de póliza ' || o.entry_type || ' #' || o.entry_number || ': ' || p_reason,
         o.currency, o.fx_rate, o.id, o.source_table, o.source_id, o.posting_rule_id, o.fin_transaction_id, o.fel_document_id,
         o.shift_closing_id, o.card_settlement_id, o.bank_movement_id, o.payroll_run_id, o.inv_count_id, o.approval_request_id)
  RETURNING id INTO v_new;
  INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit,
         debit_gtq, credit_gtq, business_unit_id, supplier_id, customer_id, employee_id, partner_id, fel_document_id)
  SELECT tenant_id, v_new, line_no, account_id, description, credit, debit, credit_gtq, debit_gtq,
         business_unit_id, supplier_id, customer_id, employee_id, partner_id, fel_document_id
    FROM acct.journal_lines WHERE tenant_id = o.tenant_id AND journal_entry_id = o.id;
  PERFORM acct.post_entry(v_new);
  RETURN v_new;
END $$;

-- Motor de reglas: genera una póliza en borrador desde un evento operativo.
-- p_amounts: {"total":1300,"net_amount":1160.71,"vat_amount":139.29,
--             "accounts":{"money_account":"<fin.accounts.id>"},"business_unit_id":"<uuid>"}
-- Idempotente: si el documento ya tiene póliza vigente del mismo tipo, devuelve esa.
CREATE OR REPLACE FUNCTION acct.apply_posting_rule(p_event_type text, p_source_table text, p_source_id uuid,
                                                   p_entry_date date, p_amounts jsonb, p_description text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE
  v_t uuid := platform.current_tenant_id();
  r acct.posting_rules%ROWTYPE;
  l record;
  v_entry uuid; v_amt numeric; v_acct uuid; v_dr numeric := 0; v_cr numeric := 0; v_n integer := 0;
  v_bu uuid := NULLIF(p_amounts ->> 'business_unit_id', '')::uuid;
BEGIN
  SELECT * INTO r FROM acct.posting_rules
   WHERE tenant_id = v_t AND event_type = p_event_type AND status = 'active'
     AND valid_from <= p_entry_date AND (valid_to IS NULL OR valid_to >= p_entry_date)
   ORDER BY priority, valid_from DESC LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No hay regla activa para el evento % al %', p_event_type, p_entry_date USING ERRCODE = 'GL007';
  END IF;

  SELECT id INTO v_entry FROM acct.journal_entries
   WHERE tenant_id = v_t AND source_table = p_source_table AND source_id = p_source_id
     AND entry_type = r.entry_type AND reverses_entry_id IS NULL AND status IN ('draft','posted');
  IF FOUND THEN RETURN v_entry; END IF;

  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description, source_table, source_id,
         posting_rule_id, process_version, fel_document_id, shift_closing_id, card_settlement_id,
         bank_movement_id, payroll_run_id, fin_transaction_id, inv_count_id)
  VALUES (v_t, r.entry_type, p_entry_date, COALESCE(p_description, r.description), p_source_table, p_source_id,
          r.id, COALESCE(r.process_key, r.rule_code) || '@' || r.version,
          CASE WHEN p_source_table = 'fel.documents'      THEN p_source_id END,
          CASE WHEN p_source_table = 'pos.shift_closings' THEN p_source_id END,
          CASE WHEN p_source_table = 'bank.card_settlements' THEN p_source_id END,
          CASE WHEN p_source_table = 'bank.movements'     THEN p_source_id END,
          CASE WHEN p_source_table = 'hr.payroll_runs'    THEN p_source_id END,
          CASE WHEN p_source_table = 'fin.transactions'   THEN p_source_id END,
          CASE WHEN p_source_table = 'inv.counts'         THEN p_source_id END)
  RETURNING id INTO v_entry;

  FOR l IN SELECT * FROM acct.posting_rule_lines WHERE tenant_id = v_t AND posting_rule_id = r.id
            ORDER BY (amount_source = '__balance__'), line_no LOOP
    v_acct := COALESCE(l.account_id, NULLIF(p_amounts -> 'accounts' ->> l.account_resolver, '')::uuid);
    IF v_acct IS NULL THEN
      RAISE EXCEPTION 'Regla %: no se pudo resolver la cuenta "%"', r.rule_code, l.account_resolver USING ERRCODE = 'GL007';
    END IF;
    IF l.amount_source = '__balance__' THEN           -- línea de cuadre (redondeo de 6 decimales FEL)
      v_amt := abs(v_dr - v_cr);
      IF v_amt = 0 OR (l.side = 'debit') <> (v_cr > v_dr) THEN CONTINUE; END IF;
    ELSE
      v_amt := round(COALESCE((p_amounts ->> l.amount_source)::numeric, 0) * l.amount_factor, 2);
    END IF;
    IF v_amt = 0 THEN CONTINUE; END IF;
    IF v_amt < 0 THEN
      RAISE EXCEPTION 'Regla %: monto negativo en "%"', r.rule_code, l.amount_source USING ERRCODE = 'GL007';
    END IF;
    v_n := v_n + 1;
    INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit, business_unit_id)
    VALUES (v_t, v_entry, v_n, v_acct, COALESCE(l.description_template, r.description),
            CASE WHEN l.side = 'debit'  THEN v_amt ELSE 0 END,
            CASE WHEN l.side = 'credit' THEN v_amt ELSE 0 END,
            CASE WHEN l.use_source_business_unit THEN v_bu END);
    IF l.side = 'debit' THEN v_dr := v_dr + v_amt; ELSE v_cr := v_cr + v_amt; END IF;
  END LOOP;
  RETURN v_entry;
END $$;

-- Cierre de periodo: valida borradores (trigger) y guarda la foto de saldos
CREATE OR REPLACE FUNCTION acct.close_period(p_period_id uuid, p_lock boolean DEFAULT false)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  UPDATE acct.fiscal_periods SET status = CASE WHEN p_lock THEN 'locked' ELSE 'closed' END
   WHERE tenant_id = platform.current_tenant_id() AND id = p_period_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Periodo % inexistente', p_period_id USING ERRCODE = 'GL002'; END IF;
  n := acct.refresh_account_balances(p_period_id);
  RETURN n;
END $$;

CREATE OR REPLACE FUNCTION acct.refresh_account_balances(p_period_id uuid)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  DELETE FROM acct.account_balances WHERE tenant_id = platform.current_tenant_id() AND fiscal_period_id = p_period_id;
  INSERT INTO acct.account_balances (tenant_id, fiscal_period_id, account_id, opening_balance, period_debit, period_credit, closing_balance)
  SELECT tenant_id, period_id, account_id, saldo_inicial, debe, haber, saldo_final
    FROM analytics.v_trial_balance
   WHERE tenant_id = platform.current_tenant_id() AND period_id = p_period_id;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- ---------------------------------------------------------------------------
-- Activos fijos y depreciación (línea recta, mensual)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.fn_fixed_asset_defaults()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.annual_rate_pct IS NULL THEN
    NEW.annual_rate_pct := COALESCE(
      CASE WHEN NEW.useful_life_months IS NOT NULL THEN round(1200.0 / NEW.useful_life_months, 4) END,
      acct.statutory_rate('dep_' || NEW.asset_class, NEW.in_service_date));
  END IF;
  IF NEW.useful_life_months IS NULL AND NEW.annual_rate_pct IS NOT NULL THEN
    NEW.useful_life_months := ceil(1200.0 / NEW.annual_rate_pct)::integer;
  END IF;
  IF NEW.accumulated_depreciation >= NEW.historical_cost - NEW.residual_value AND NEW.status = 'active' THEN
    NEW.status := 'fully_depreciated';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_fixed_asset_defaults BEFORE INSERT OR UPDATE ON acct.fixed_assets
  FOR EACH ROW EXECUTE FUNCTION acct.fn_fixed_asset_defaults();

-- Cuota mensual: (costo - residual) * tasa / 12, sin exceder lo pendiente
CREATE OR REPLACE FUNCTION acct.monthly_depreciation(p_asset_id uuid, p_month date)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT CASE
           WHEN a.status <> 'active' OR date_trunc('month', a.in_service_date) > date_trunc('month', p_month) THEN 0
           ELSE LEAST(round((a.historical_cost - a.residual_value) * a.annual_rate_pct / 100 / 12, 2),
                      a.historical_cost - a.residual_value - a.accumulated_depreciation
                        - COALESCE((SELECT sum(s.depreciation_amount) FROM acct.depreciation_schedules s
                                     WHERE s.tenant_id = a.tenant_id AND s.fixed_asset_id = a.id AND s.status = 'planned'
                                       AND s.period_month < date_trunc('month', p_month)::date), 0))
         END
    FROM acct.fixed_assets a
   WHERE a.tenant_id = platform.current_tenant_id() AND a.id = p_asset_id
$$;

-- Genera la depreciación del periodo para todos los activos y una póliza en borrador
CREATE OR REPLACE FUNCTION acct.generate_depreciation(p_period_id uuid)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE
  v_t uuid := platform.current_tenant_id();
  p acct.fiscal_periods%ROWTYPE; a record; v_amt numeric; v_entry uuid; v_n integer := 0;
BEGIN
  SELECT * INTO p FROM acct.fiscal_periods WHERE tenant_id = v_t AND id = p_period_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Periodo inexistente' USING ERRCODE = 'GL002'; END IF;
  SELECT id INTO v_entry FROM acct.journal_entries
   WHERE tenant_id = v_t AND source_table = 'acct.fiscal_periods' AND source_id = p_period_id
     AND entry_type = 'depreciacion' AND reverses_entry_id IS NULL AND status IN ('draft','posted');
  IF FOUND THEN RETURN v_entry; END IF;

  INSERT INTO acct.journal_entries (tenant_id, fiscal_period_id, entry_type, entry_date, description, source_table, source_id)
  VALUES (v_t, p.id, 'depreciacion', p.end_date, 'Depreciación ' || to_char(p.start_date, 'YYYY-MM'), 'acct.fiscal_periods', p.id)
  RETURNING id INTO v_entry;

  FOR a IN SELECT * FROM acct.fixed_assets WHERE tenant_id = v_t AND status = 'active'
            AND date_trunc('month', in_service_date) <= p.start_date ORDER BY asset_code LOOP
    v_amt := acct.monthly_depreciation(a.id, p.start_date);
    CONTINUE WHEN v_amt IS NULL OR v_amt <= 0;
    INSERT INTO acct.depreciation_schedules (tenant_id, fixed_asset_id, fiscal_period_id, period_month,
           depreciation_amount, accumulated_after, net_book_value_after, journal_entry_id)
    VALUES (v_t, a.id, p.id, p.start_date, v_amt, a.accumulated_depreciation + v_amt,
            a.historical_cost - a.accumulated_depreciation - v_amt, v_entry)
    ON CONFLICT (tenant_id, fixed_asset_id, period_month) DO NOTHING;
    IF FOUND THEN
      INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, business_unit_id)
      VALUES (v_t, v_entry, v_n + 1, a.expense_account_id, 'Depreciación ' || a.asset_code, v_amt, a.business_unit_id);
      INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, credit, business_unit_id)
      VALUES (v_t, v_entry, v_n + 2, a.accumulated_dep_account_id, 'Depreciación acumulada ' || a.asset_code, v_amt, a.business_unit_id);
      v_n := v_n + 2;
    END IF;
  END LOOP;
  IF v_n = 0 THEN
    DELETE FROM acct.journal_entries WHERE tenant_id = v_t AND id = v_entry;
    RETURN NULL;
  END IF;
  RETURN v_entry;
END $$;

-- Al contabilizar la depreciación se actualiza el acumulado del activo; una vez
-- contabilizada, la cuota no se edita (solo se cancela por reversión).
CREATE OR REPLACE FUNCTION acct.fn_depreciation_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status = 'posted' THEN RAISE EXCEPTION 'Cuota de depreciación contabilizada: no se borra' USING ERRCODE = 'GL003'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'posted' THEN
    IF NEW.status = 'cancelled' AND NEW.depreciation_amount = OLD.depreciation_amount THEN
      UPDATE acct.fixed_assets SET accumulated_depreciation = accumulated_depreciation - OLD.depreciation_amount,
             status = CASE WHEN status = 'fully_depreciated' THEN 'active' ELSE status END
       WHERE tenant_id = OLD.tenant_id AND id = OLD.fixed_asset_id;
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Cuota de depreciación contabilizada: inmutable' USING ERRCODE = 'GL003';
  END IF;
  IF NEW.status = 'posted' AND (TG_OP = 'INSERT' OR OLD.status <> 'posted') THEN
    IF NOT EXISTS (SELECT 1 FROM acct.journal_entries e WHERE e.tenant_id = NEW.tenant_id
                     AND e.id = NEW.journal_entry_id AND e.status = 'posted') THEN
      RAISE EXCEPTION 'La cuota solo pasa a posted con su póliza contabilizada' USING ERRCODE = 'GL003';
    END IF;
    UPDATE acct.fixed_assets SET accumulated_depreciation = accumulated_depreciation + NEW.depreciation_amount
     WHERE tenant_id = NEW.tenant_id AND id = NEW.fixed_asset_id;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_depreciation_guard BEFORE INSERT OR UPDATE OR DELETE ON acct.depreciation_schedules
  FOR EACH ROW EXECUTE FUNCTION acct.fn_depreciation_guard();

-- ---------------------------------------------------------------------------
-- Provisiones laborales
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.fn_labor_provision_defaults()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.status = 'posted' AND NOT (NEW.status = 'cancelled'
       AND (to_jsonb(NEW) - ARRAY['status','updated_at']) = (to_jsonb(OLD) - ARRAY['status','updated_at'])) THEN
    RAISE EXCEPTION 'Provisión contabilizada: inmutable' USING ERRCODE = 'GL003';
  END IF;
  IF NEW.movement_type = 'accrual' THEN
    NEW.rate_pct := COALESCE(NEW.rate_pct, acct.statutory_rate('prov_' || NEW.provision_type, NEW.period_month));
    NEW.amount   := COALESCE(NEW.amount, round(NEW.base_amount * NEW.rate_pct / 100, 2));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_labor_provision_defaults BEFORE INSERT OR UPDATE ON acct.labor_provisions
  FOR EACH ROW EXECUTE FUNCTION acct.fn_labor_provision_defaults();

-- Provisión mensual desde una planilla: base = salario ordinario + extraordinario
-- (la bonificación incentivo no forma parte de la base de prestaciones).
CREATE OR REPLACE FUNCTION acct.generate_labor_provisions(p_payroll_run_id uuid)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v_t uuid := platform.current_tenant_id(); n integer;
BEGIN
  INSERT INTO acct.labor_provisions (tenant_id, employee_id, payroll_run_id, period_month, provision_type, movement_type, base_amount)
  SELECT v_t, pl.employee_id, pr.id, date_trunc('month', pr.period_to)::date, t.ptype, 'accrual',
         pl.base_salary + pl.extra_shifts
    FROM hr.payroll_runs pr
    JOIN hr.payroll_lines pl ON pl.tenant_id = pr.tenant_id AND pl.payroll_run_id = pr.id
    CROSS JOIN (VALUES ('aguinaldo'),('bono14'),('vacaciones'),('indemnizacion')) t(ptype)
   WHERE pr.tenant_id = v_t AND pr.id = p_payroll_run_id
     AND pr.frequency NOT IN ('bono14','aguinaldo')
     AND pl.base_salary + pl.extra_shifts > 0
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- ---------------------------------------------------------------------------
-- Borrador de la declaración mensual de IVA (régimen general) desde los libros SAT
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION acct.prepare_vat_filing(p_month date)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE
  v_t uuid := platform.current_tenant_id();
  m date := date_trunc('month', p_month)::date;
  v_prof uuid; v_base numeric; v_deb numeric; v_cred numeric; v_prev numeric; v_ret numeric; v_net numeric; v_id uuid;
BEGIN
  SELECT id INTO v_prof FROM acct.tax_profiles WHERE tenant_id = v_t AND vat_regime = 'iva_general'
     AND valid_from <= m AND (valid_to IS NULL OR valid_to >= m);
  IF v_prof IS NULL THEN RAISE EXCEPTION 'El negocio no tiene perfil de IVA general vigente para %', m; END IF;
  SELECT COALESCE(sum(base_gravada),0), COALESCE(sum(iva_debito_fiscal),0) INTO v_base, v_deb
    FROM analytics.v_sat_libro_ventas WHERE tenant_id = v_t AND periodo = m;
  SELECT COALESCE(sum(credito_fiscal_deducible),0) INTO v_cred
    FROM analytics.v_sat_libro_compras WHERE tenant_id = v_t AND periodo = m;
  SELECT COALESCE(sum(amount),0) INTO v_ret FROM fel.withholdings
   WHERE tenant_id = v_t AND tax_type = 'IVA' AND role = 'withheld_from_us' AND date_trunc('month', withholding_date) = m;
  SELECT COALESCE(f.credit_carryforward_next, 0) INTO v_prev FROM acct.tax_filings f
   WHERE f.tenant_id = v_t AND f.tax_type = 'IVA' AND f.period_start = (m - interval '1 month')::date
     AND f.status <> 'rectified' ORDER BY f.created_at DESC LIMIT 1;
  v_prev := COALESCE(v_prev, 0);
  v_net := round(v_deb, 2) - round(v_cred, 2) - v_prev - v_ret;
  INSERT INTO acct.tax_filings (tenant_id, tax_profile_id, tax_type, period_kind, period_start, period_end, form_code,
         taxable_base, debit_fiscal, credit_fiscal, credit_carryforward_prev, withholdings_creditable, tax_amount,
         amount_payable, credit_carryforward_next, due_date, prepared_by, process_version)
  VALUES (v_t, v_prof, 'IVA', 'mensual', m, (m + interval '1 month - 1 day')::date, 'SAT-2237',
          round(v_base, 2), round(v_deb, 2), round(v_cred, 2), v_prev, v_ret, round(v_deb, 2) - round(v_cred, 2),
          GREATEST(v_net, 0), GREATEST(-v_net, 0),
          (m + interval '2 month - 1 day')::date,   -- referencia: último día del mes siguiente (ajustar a día hábil)
          NULLIF(current_setting('app.actor_id', true), ''), NULLIF(current_setting('app.process_version', true), ''))
  ON CONFLICT (tenant_id, tax_type, period_start, period_end) WHERE status <> 'rectified' AND rectifies_filing_id IS NULL
  DO UPDATE SET taxable_base = EXCLUDED.taxable_base, debit_fiscal = EXCLUDED.debit_fiscal, credit_fiscal = EXCLUDED.credit_fiscal,
                credit_carryforward_prev = EXCLUDED.credit_carryforward_prev, withholdings_creditable = EXCLUDED.withholdings_creditable,
                tax_amount = EXCLUDED.tax_amount, amount_payable = EXCLUDED.amount_payable,
                credit_carryforward_next = EXCLUDED.credit_carryforward_next
          WHERE acct.tax_filings.status = 'draft'
  RETURNING id INTO v_id;
  RETURN v_id;
END $$;

-- Una declaración presentada o pagada no se modifica (se rectifica con otra fila)
CREATE OR REPLACE FUNCTION acct.fn_tax_filing_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Declaración % presentada: no se borra', OLD.id USING ERRCODE = 'GL003'; END IF;
    RETURN OLD;
  END IF;
  IF OLD.status IN ('filed','paid') THEN
    IF (to_jsonb(NEW) - ARRAY['status','paid_at','bank_movement_id','fin_transaction_id','journal_entry_id','receipt_attachment_id','updated_at','notes'])
       <> (to_jsonb(OLD) - ARRAY['status','paid_at','bank_movement_id','fin_transaction_id','journal_entry_id','receipt_attachment_id','updated_at','notes'])
       OR (OLD.status = 'paid' AND NEW.status NOT IN ('paid','rectified')) THEN
      RAISE EXCEPTION 'Declaración % ya presentada: solo se registra el pago o se rectifica', OLD.id USING ERRCODE = 'GL003';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_tax_filing_guard BEFORE UPDATE OR DELETE ON acct.tax_filings
  FOR EACH ROW EXECUTE FUNCTION acct.fn_tax_filing_guard();
