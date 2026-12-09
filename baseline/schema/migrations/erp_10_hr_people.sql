-- =============================================================================
-- HR v2.3 – Gestión de personas: estructura organizacional, descriptores de
-- puesto, expediente y movimientos, turnos, ausencias y vacaciones, definición
-- de pago y conceptos de planilla, evaluaciones de desempeño y clima laboral.
-- Todas las tablas: tenant_id + FKs compuestas + RLS (tenant y módulo 'hr',
-- aplicadas por el bloque genérico de 40_functions_rls.sql) + auditoría.
-- Códigos de error propios: HR001…HR014 (ver documento, sección 12).
-- =============================================================================

-- Aprobación humana vigente (approved / executed) para acciones de personal
CREATE OR REPLACE FUNCTION hr.assert_human_approval(p_tenant uuid, p_approval uuid, p_what text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  SELECT a.status INTO v_status FROM platform.approval_requests a WHERE a.tenant_id = p_tenant AND a.id = p_approval;
  IF v_status IS NULL OR v_status NOT IN ('approved','executed') THEN
    RAISE EXCEPTION '% requiere una aprobación humana aprobada (estado actual: %)', p_what, COALESCE(v_status, 'ninguna')
      USING ERRCODE = 'HR002';
  END IF;
END $$;

-- Días laborables entre dos fechas (lunes a sábado; el domingo es el descanso semanal)
CREATE OR REPLACE FUNCTION hr.working_days(p_from date, p_to date)
RETURNS integer LANGUAGE sql IMMUTABLE AS $$
  SELECT count(*)::integer FROM generate_series(p_from, p_to, interval '1 day') d WHERE extract(isodow FROM d) <> 7
$$;

-- ---------------------------------------------------------------------------
-- 1) Estructura organizacional y descriptores de puesto
-- ---------------------------------------------------------------------------
CREATE TABLE hr.departments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code                 text NOT NULL,
    name                 text NOT NULL,
    parent_department_id uuid,                   -- jerarquía de áreas (Operaciones > Barra)
    business_unit_id     uuid,                   -- unidad de negocio / centro de costo
    branch_id            uuid,                   -- sucursal (NULL = corporativo)
    cost_center_code     text,
    expense_account_id   uuid,                   -- cuenta de gasto de planilla por defecto del área
    head_employee_id     uuid,                   -- jefe responsable
    is_active            boolean NOT NULL DEFAULT true,
    notes                text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, parent_department_id) REFERENCES hr.departments (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id)     REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id)            REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, expense_account_id)   REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, head_employee_id)     REFERENCES hr.employees (tenant_id, id),
    CHECK (parent_department_id IS NULL OR parent_department_id <> id)
);
CREATE INDEX departments_parent_idx ON hr.departments (tenant_id, parent_department_id);

CREATE TABLE hr.job_positions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code                   text NOT NULL,
    title                  text NOT NULL,          -- Bartender, Jefe de barra, Gerente de operaciones…
    department_id          uuid NOT NULL,
    reports_to_position_id uuid,                   -- organigrama: puesto al que reporta
    branch_id              uuid,
    hierarchy_level        smallint NOT NULL DEFAULT 5 CHECK (hierarchy_level BETWEEN 1 AND 15),  -- 1 = dirección
    salary_band_min        core.money CHECK (salary_band_min IS NULL OR salary_band_min >= 0),
    salary_band_max        core.money,
    headcount_planned      integer NOT NULL DEFAULT 1 CHECK (headcount_planned >= 0),   -- plazas autorizadas
    default_contract_type  text CHECK (default_contract_type IN ('indefinido','plazo_fijo','servicios_profesionales','medio_tiempo','por_turnos')),
    tip_group              text CHECK (tip_group IN ('servicio','limpieza','admin','none')),
    status                 text NOT NULL DEFAULT 'active' CHECK (status IN ('active','frozen','archived')),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, department_id)          REFERENCES hr.departments (tenant_id, id),
    FOREIGN KEY (tenant_id, reports_to_position_id) REFERENCES hr.job_positions (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id)              REFERENCES platform.branches (tenant_id, id),
    CHECK (reports_to_position_id IS NULL OR reports_to_position_id <> id),
    CHECK (salary_band_max IS NULL OR salary_band_min IS NULL OR salary_band_max >= salary_band_min)
);
CREATE INDEX job_positions_dept_idx ON hr.job_positions (tenant_id, department_id);
CREATE INDEX job_positions_reports_idx ON hr.job_positions (tenant_id, reports_to_position_id);

-- Evita ciclos en la jerarquía de departamentos y de puestos
CREATE OR REPLACE FUNCTION hr.fn_hierarchy_no_cycle()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_parent uuid; v_found boolean;
BEGIN
  IF TG_TABLE_NAME = 'departments' THEN v_parent := NEW.parent_department_id; ELSE v_parent := NEW.reports_to_position_id; END IF;
  IF v_parent IS NULL THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME = 'departments' THEN
    WITH RECURSIVE up AS (
      SELECT d.id, d.parent_department_id FROM hr.departments d WHERE d.tenant_id = NEW.tenant_id AND d.id = v_parent
      UNION
      SELECT d.id, d.parent_department_id FROM hr.departments d JOIN up ON d.tenant_id = NEW.tenant_id AND d.id = up.parent_department_id
    ) SELECT EXISTS (SELECT 1 FROM up WHERE id = NEW.id) INTO v_found;
  ELSE
    WITH RECURSIVE up AS (
      SELECT p.id, p.reports_to_position_id FROM hr.job_positions p WHERE p.tenant_id = NEW.tenant_id AND p.id = v_parent
      UNION
      SELECT p.id, p.reports_to_position_id FROM hr.job_positions p JOIN up ON p.tenant_id = NEW.tenant_id AND p.id = up.reports_to_position_id
    ) SELECT EXISTS (SELECT 1 FROM up WHERE id = NEW.id) INTO v_found;
  END IF;
  IF v_found THEN
    RAISE EXCEPTION 'La jerarquía de % quedaría circular', TG_TABLE_NAME USING ERRCODE = 'HR001';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_departments_no_cycle BEFORE INSERT OR UPDATE OF parent_department_id ON hr.departments
  FOR EACH ROW EXECUTE FUNCTION hr.fn_hierarchy_no_cycle();
CREATE TRIGGER trg_job_positions_no_cycle BEFORE INSERT OR UPDATE OF reports_to_position_id ON hr.job_positions
  FOR EACH ROW EXECUTE FUNCTION hr.fn_hierarchy_no_cycle();

-- Descriptores de puesto versionados
CREATE TABLE hr.job_descriptions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    position_id        uuid NOT NULL,
    version            integer,                     -- correlativo por puesto (lo asigna el trigger)
    objective          text NOT NULL,               -- objetivo del puesto
    responsibilities   jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(responsibilities) = 'array'),
    competencies       jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(competencies) = 'array'),   -- competencias y requisitos
    education          text,                        -- formación
    experience         text,                        -- experiencia
    kpis               jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(kpis) = 'array'),            -- indicadores esperados
    working_conditions text,                        -- horario, ambiente, esfuerzo físico
    valid_from         date,
    valid_to           date,
    status             text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','archived')),
    approved_by_employee_id uuid,
    approved_at        timestamptz,
    attachment_id      uuid,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, position_id, version),
    FOREIGN KEY (tenant_id, position_id)            REFERENCES hr.job_positions (tenant_id, id),
    FOREIGN KEY (tenant_id, approved_by_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)          REFERENCES core.attachments (tenant_id, id),
    CHECK (status = 'draft' OR (valid_from IS NOT NULL AND jsonb_array_length(responsibilities) > 0)),
    CHECK (valid_to IS NULL OR valid_from IS NULL OR valid_to >= valid_from)
);
CREATE UNIQUE INDEX job_descriptions_one_active_uq ON hr.job_descriptions (tenant_id, position_id) WHERE status = 'active';

CREATE OR REPLACE FUNCTION hr.fn_job_description_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT COALESCE(max(version), 0) + 1 INTO NEW.version FROM hr.job_descriptions
     WHERE tenant_id = NEW.tenant_id AND position_id = NEW.position_id;
    IF NEW.status <> 'draft' THEN
      RAISE EXCEPTION 'Un descriptor nace en borrador' USING ERRCODE = 'HR003';
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.status = 'archived' THEN
    RAISE EXCEPTION 'El descriptor v% está archivado y es inmutable', OLD.version USING ERRCODE = 'HR003';
  END IF;
  IF OLD.status = 'active' THEN
    IF NEW.status <> 'archived' OR (to_jsonb(NEW) - ARRAY['status','valid_to','updated_at']) <> (to_jsonb(OLD) - ARRAY['status','valid_to','updated_at']) THEN
      RAISE EXCEPTION 'Un descriptor vigente no se edita: cree una nueva versión' USING ERRCODE = 'HR003';
    END IF;
    NEW.valid_to := COALESCE(NEW.valid_to, CURRENT_DATE);
    RETURN NEW;
  END IF;
  IF NEW.status = 'archived' THEN
    RAISE EXCEPTION 'Un borrador no se archiva: se borra o se activa' USING ERRCODE = 'HR003';
  END IF;
  IF NEW.status = 'active' THEN
    NEW.approved_at := COALESCE(NEW.approved_at, now());
    -- la versión vigente anterior pasa a archivo con fin de vigencia
    UPDATE hr.job_descriptions SET status = 'archived', valid_to = GREATEST(valid_from, NEW.valid_from - 1)
     WHERE tenant_id = NEW.tenant_id AND position_id = NEW.position_id AND status = 'active' AND id <> NEW.id;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_job_description_guard BEFORE INSERT OR UPDATE ON hr.job_descriptions
  FOR EACH ROW EXECUTE FUNCTION hr.fn_job_description_guard();

-- Expediente: FKs a la estructura, sincronía de estado e is_active
ALTER TABLE hr.employees
  ADD CONSTRAINT employees_department_fk FOREIGN KEY (tenant_id, department_id) REFERENCES hr.departments (tenant_id, id),
  ADD CONSTRAINT employees_position_fk   FOREIGN KEY (tenant_id, position_id)   REFERENCES hr.job_positions (tenant_id, id);
CREATE INDEX employees_department_idx ON hr.employees (tenant_id, department_id);
CREATE INDEX employees_position_idx ON hr.employees (tenant_id, position_id);

CREATE OR REPLACE FUNCTION hr.fn_employee_sync()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.is_active := NEW.employee_status <> 'terminated';
  IF NEW.document_type = 'DPI' AND NEW.document_number IS NOT NULL THEN
    NEW.national_id_last4 := right(NEW.document_number, 4);
  END IF;
  IF NEW.payroll_bank_account_number IS NOT NULL THEN
    NEW.bank_account_masked := '****' || right(NEW.payroll_bank_account_number, 4);
  END IF;
  IF NEW.position_id IS NOT NULL AND NEW.department_id IS NULL THEN
    SELECT department_id INTO NEW.department_id FROM hr.job_positions WHERE tenant_id = NEW.tenant_id AND id = NEW.position_id;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_employee_sync BEFORE INSERT OR UPDATE ON hr.employees
  FOR EACH ROW EXECUTE FUNCTION hr.fn_employee_sync();

-- ---------------------------------------------------------------------------
-- 2) Definición de pago (antes de los movimientos, que la actualizan)
-- ---------------------------------------------------------------------------
CREATE TABLE hr.pay_concepts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code               text NOT NULL,              -- SALARIO, BONIF_INCENTIVO, IGSS_LABORAL…
    name               text NOT NULL,
    concept_kind       text NOT NULL CHECK (concept_kind IN ('earning','deduction','employer_contribution','provision')),
    calc_method        text NOT NULL DEFAULT 'manual' CHECK (calc_method IN ('fixed','pct_of_base','hours','days','manual')),
    default_rate_pct   numeric(7,4) CHECK (default_rate_pct IS NULL OR (default_rate_pct >= 0 AND default_rate_pct <= 100)),
    default_amount     core.money CHECK (default_amount IS NULL OR default_amount >= 0),
    hour_multiplier    numeric(5,2) CHECK (hour_multiplier IS NULL OR hour_multiplier > 0),   -- horas extra 1.5 / 2
    is_igss_subject    boolean NOT NULL DEFAULT false,   -- afecto a cuotas IGSS
    is_isr_subject     boolean NOT NULL DEFAULT false,   -- afecto a ISR del empleado
    is_provision_base  boolean NOT NULL DEFAULT false,   -- forma parte de la base de prestaciones
    is_recurring       boolean NOT NULL DEFAULT false,
    provision_type     text CHECK (provision_type IN ('aguinaldo','bono14','vacaciones','indemnizacion')),
    payroll_line_field text CHECK (payroll_line_field IN ('base_salary','extra_shifts','incentive_bonus','tips','other_income',
                                                          'igss_employee','isr_withheld','loan_deduction','other_deductions',
                                                          'igss_employer','irtra_intecap')),   -- columna resumen en hr.payroll_lines
    debit_account_id   uuid,                       -- Debe (gasto o pasivo que se cancela)
    credit_account_id  uuid,                       -- Haber (sueldos por pagar, IGSS por pagar, provisión…)
    legal_basis        text,
    sort_order         integer NOT NULL DEFAULT 100,
    is_active          boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, debit_account_id)  REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, credit_account_id) REFERENCES fin.accounts (tenant_id, id),
    CHECK (concept_kind = 'earning' OR NOT (is_igss_subject OR is_isr_subject OR is_provision_base)),
    CHECK ((concept_kind = 'provision') = (provision_type IS NOT NULL)),
    CHECK (concept_kind <> 'provision' OR payroll_line_field IS NULL),
    CHECK (calc_method <> 'pct_of_base' OR default_rate_pct IS NOT NULL),
    CHECK (calc_method <> 'fixed' OR default_amount IS NOT NULL),
    CHECK (debit_account_id IS NULL OR credit_account_id IS NULL OR debit_account_id <> credit_account_id),
    CHECK (payroll_line_field IS NULL OR
           (concept_kind = 'earning' AND payroll_line_field IN ('base_salary','extra_shifts','incentive_bonus','tips','other_income')) OR
           (concept_kind = 'deduction' AND payroll_line_field IN ('igss_employee','isr_withheld','loan_deduction','other_deductions')) OR
           (concept_kind = 'employer_contribution' AND payroll_line_field IN ('igss_employer','irtra_intecap')))
);

-- Catálogo de referencia Guatemala (tasas a validar con el contador). Cuentas opcionales por código:
-- p_accounts = {"SALARIO": {"debit": "<uuid>", "credit": "<uuid>"}, ...}
CREATE OR REPLACE FUNCTION hr.seed_guatemala_pay_concepts(p_accounts jsonb DEFAULT '{}'::jsonb)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v_t uuid := platform.current_tenant_id(); n integer;
BEGIN
  INSERT INTO hr.pay_concepts (tenant_id, code, name, concept_kind, calc_method, default_rate_pct, default_amount, hour_multiplier,
         is_igss_subject, is_isr_subject, is_provision_base, is_recurring, provision_type, payroll_line_field, legal_basis, sort_order,
         debit_account_id, credit_account_id)
  SELECT v_t, c.code, c.name, c.kind, c.method, c.rate, c.amount, c.mult, c.igss, c.isr, c.prov, c.recur, c.ptype, c.field, c.basis, c.ord,
         NULLIF(p_accounts #>> ARRAY[c.code, 'debit'], '')::uuid, NULLIF(p_accounts #>> ARRAY[c.code, 'credit'], '')::uuid
    FROM (VALUES
      ('SALARIO','Salario ordinario','earning','days',NULL::numeric,NULL::numeric,NULL::numeric,true,true,true,true,NULL,'base_salary','Código de Trabajo',10),
      ('BONIF_INCENTIVO','Bonificación incentivo','earning','fixed',NULL,250,NULL,false,true,false,true,NULL,'incentive_bonus','Decreto 78-89 y 37-2001',20),
      ('HORAS_EXTRA_SIMPLES','Horas extra (1.5x)','earning','hours',NULL,NULL,1.5,true,true,true,false,NULL,'extra_shifts','Código de Trabajo art. 121',30),
      ('HORAS_EXTRA_DOBLES','Horas extra en asueto/descanso (2x)','earning','hours',NULL,NULL,2,true,true,true,false,NULL,'extra_shifts','Código de Trabajo art. 128',31),
      ('COMISIONES','Comisiones','earning','manual',NULL,NULL,NULL,true,true,true,false,NULL,'other_income',NULL,40),
      ('PROPINAS','Propinas distribuidas','earning','manual',NULL,NULL,NULL,false,true,false,false,NULL,'tips',NULL,41),
      ('AGUINALDO','Aguinaldo','earning','manual',NULL,NULL,NULL,false,false,false,false,NULL,'other_income','Decreto 76-78',50),
      ('BONO14','Bono 14','earning','manual',NULL,NULL,NULL,false,false,false,false,NULL,'other_income','Decreto 42-92',51),
      ('IGSS_LABORAL','Cuota laboral IGSS','deduction','pct_of_base',4.83,NULL,NULL,false,false,false,true,NULL,'igss_employee','Ley Orgánica del IGSS',60),
      ('ISR_EMPLEADO','Retención ISR asalariados','deduction','manual',NULL,NULL,NULL,false,false,false,false,NULL,'isr_withheld','Decreto 10-2012',61),
      ('ANTICIPO','Anticipo de salario','deduction','manual',NULL,NULL,NULL,false,false,false,false,NULL,'other_deductions',NULL,62),
      ('PRESTAMO','Descuento de préstamo','deduction','manual',NULL,NULL,NULL,false,false,false,false,NULL,'loan_deduction',NULL,63),
      ('DESC_AUSENCIA','Descuento por ausencia o permiso sin goce','deduction','days',NULL,NULL,NULL,false,false,false,false,NULL,'other_deductions',NULL,64),
      ('DESC_SUSPENSION','Descuento por suspensión disciplinaria','deduction','days',NULL,NULL,NULL,false,false,false,false,NULL,'other_deductions',NULL,65),
      ('IGSS_PATRONAL','Cuota patronal IGSS','employer_contribution','pct_of_base',10.67,NULL,NULL,false,false,false,true,NULL,'igss_employer','Ley Orgánica del IGSS',70),
      ('IRTRA','Cuota patronal IRTRA','employer_contribution','pct_of_base',1,NULL,NULL,false,false,false,true,NULL,'irtra_intecap','Decreto 1528',71),
      ('INTECAP','Cuota patronal INTECAP','employer_contribution','pct_of_base',1,NULL,NULL,false,false,false,true,NULL,'irtra_intecap','Decreto 17-72',72),
      ('PROV_AGUINALDO','Provisión de aguinaldo','provision','pct_of_base',8.33,NULL,NULL,false,false,false,true,'aguinaldo',NULL,'Decreto 76-78',80),
      ('PROV_BONO14','Provisión de Bono 14','provision','pct_of_base',8.33,NULL,NULL,false,false,false,true,'bono14',NULL,'Decreto 42-92',81),
      ('PROV_VACACIONES','Provisión de vacaciones','provision','pct_of_base',4.17,NULL,NULL,false,false,false,true,'vacaciones',NULL,'Código de Trabajo art. 130',82),
      ('PROV_INDEMNIZACION','Provisión de indemnización','provision','pct_of_base',9.72,NULL,NULL,false,false,false,true,'indemnizacion',NULL,'Código de Trabajo art. 82',83)
    ) AS c(code, name, kind, method, rate, amount, mult, igss, isr, prov, recur, ptype, field, basis, ord)
  ON CONFLICT (tenant_id, code) DO NOTHING;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

CREATE TABLE hr.employee_compensation (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id        uuid NOT NULL,
    valid_from         date NOT NULL,
    valid_to           date,                         -- NULL = vigente
    base_salary        core.money NOT NULL DEFAULT 0 CHECK (base_salary >= 0),   -- mensual (o por periodo según frecuencia)
    incentive_bonus    core.money NOT NULL DEFAULT 250 CHECK (incentive_bonus >= 0),
    pay_frequency      text NOT NULL DEFAULT 'mensual' CHECK (pay_frequency IN ('semanal','quincenal','mensual','por_hora')),
    hourly_rate        numeric(12,4) CHECK (hourly_rate IS NULL OR hourly_rate > 0),
    payment_method     text NOT NULL DEFAULT 'deposito' CHECK (payment_method IN ('deposito','cheque','efectivo')),
    currency           char(3) NOT NULL DEFAULT 'GTQ',
    recurring_concepts jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(recurring_concepts) = 'array'),  -- [{"code":"COMISIONES","amount":300}]
    employee_movement_id uuid,                        -- movimiento que originó el cambio (FK abajo)
    approval_request_id uuid,
    notes              text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)         REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (valid_to IS NULL OR valid_to >= valid_from),
    CHECK (pay_frequency <> 'por_hora' OR hourly_rate IS NOT NULL),
    CHECK (pay_frequency = 'por_hora' OR base_salary > 0)
);
CREATE UNIQUE INDEX employee_compensation_from_uq ON hr.employee_compensation (tenant_id, employee_id, valid_from);
CREATE UNIQUE INDEX employee_compensation_open_uq ON hr.employee_compensation (tenant_id, employee_id) WHERE valid_to IS NULL;

-- Equivalente mensual de una compensación (para masa salarial y bandas)
CREATE OR REPLACE FUNCTION hr.monthly_equivalent(p_base numeric, p_frequency text, p_hourly numeric, p_weekly_hours numeric DEFAULT NULL)
RETURNS numeric LANGUAGE sql IMMUTABLE AS $$
  SELECT round(CASE p_frequency
           WHEN 'mensual'   THEN p_base
           WHEN 'quincenal' THEN p_base
           WHEN 'semanal'   THEN p_base
           WHEN 'por_hora'  THEN COALESCE(p_hourly, 0) * COALESCE(p_weekly_hours, 0) * 52 / 12
         END, 2)
$$;
COMMENT ON FUNCTION hr.monthly_equivalent IS 'base_salary se guarda siempre como salario mensual; la frecuencia indica cómo se paga';

CREATE OR REPLACE FUNCTION hr.fn_compensation_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e hr.employees%ROWTYPE; p hr.job_positions%ROWTYPE; v_monthly numeric;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF EXISTS (SELECT 1 FROM hr.payroll_lines pl JOIN hr.payroll_runs pr ON pr.tenant_id = pl.tenant_id AND pr.id = pl.payroll_run_id
                WHERE pl.tenant_id = OLD.tenant_id AND pl.employee_id = OLD.employee_id AND pr.status IN ('approved','paid')
                  AND pr.period_to >= OLD.valid_from AND (OLD.valid_to IS NULL OR pr.period_from <= OLD.valid_to)) THEN
      RAISE EXCEPTION 'La compensación ya se usó en una planilla aprobada' USING ERRCODE = 'HR003';
    END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND (NEW.employee_id, NEW.valid_from, NEW.base_salary, NEW.incentive_bonus, NEW.pay_frequency, NEW.hourly_rate)
       IS DISTINCT FROM (OLD.employee_id, OLD.valid_from, OLD.base_salary, OLD.incentive_bonus, OLD.pay_frequency, OLD.hourly_rate) THEN
    RAISE EXCEPTION 'La compensación es histórica: registre una nueva vigencia en lugar de editarla' USING ERRCODE = 'HR003';
  END IF;
  SELECT * INTO e FROM hr.employees WHERE tenant_id = NEW.tenant_id AND id = NEW.employee_id;
  IF TG_OP = 'INSERT' THEN
    -- cierra la vigencia abierta anterior y no permite traslapes
    UPDATE hr.employee_compensation SET valid_to = NEW.valid_from - 1
     WHERE tenant_id = NEW.tenant_id AND employee_id = NEW.employee_id AND valid_to IS NULL AND valid_from < NEW.valid_from;
    IF EXISTS (SELECT 1 FROM hr.employee_compensation c WHERE c.tenant_id = NEW.tenant_id AND c.employee_id = NEW.employee_id
                AND c.valid_from <= COALESCE(NEW.valid_to, 'infinity'::date) AND COALESCE(c.valid_to, 'infinity'::date) >= NEW.valid_from) THEN
      RAISE EXCEPTION 'La vigencia de la compensación se traslapa con otra' USING ERRCODE = 'HR007';
    END IF;
    -- banda salarial del puesto (solo salario mensual)
    IF e.position_id IS NOT NULL AND NEW.pay_frequency <> 'por_hora' THEN
      SELECT * INTO p FROM hr.job_positions WHERE tenant_id = NEW.tenant_id AND id = e.position_id;
      IF (p.salary_band_min IS NOT NULL AND NEW.base_salary < p.salary_band_min)
         OR (p.salary_band_max IS NOT NULL AND NEW.base_salary > p.salary_band_max) THEN
        RAISE EXCEPTION 'Salario Q% fuera de la banda del puesto % (Q% – Q%)', NEW.base_salary, p.title, p.salary_band_min, p.salary_band_max
          USING ERRCODE = 'HR004';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_compensation_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.employee_compensation
  FOR EACH ROW EXECUTE FUNCTION hr.fn_compensation_guard();

-- La compensación vigente se refleja en el expediente (campos de v1 siguen funcionando)
CREATE OR REPLACE FUNCTION hr.fn_compensation_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.valid_from <= CURRENT_DATE AND (NEW.valid_to IS NULL OR NEW.valid_to >= CURRENT_DATE) THEN
    UPDATE hr.employees SET base_salary = NEW.base_salary,
           pay_frequency = NEW.pay_frequency
     WHERE tenant_id = NEW.tenant_id AND id = NEW.employee_id
       AND (base_salary, pay_frequency) IS DISTINCT FROM (NEW.base_salary, NEW.pay_frequency);
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_compensation_after AFTER INSERT ON hr.employee_compensation
  FOR EACH ROW EXECUTE FUNCTION hr.fn_compensation_after();

-- Compensación vigente a una fecha
CREATE OR REPLACE FUNCTION hr.current_compensation(p_employee uuid, p_date date DEFAULT CURRENT_DATE)
RETURNS hr.employee_compensation LANGUAGE sql STABLE AS $$
  SELECT c.* FROM hr.employee_compensation c
   WHERE c.tenant_id = platform.current_tenant_id() AND c.employee_id = p_employee
     AND c.valid_from <= p_date AND (c.valid_to IS NULL OR c.valid_to >= p_date)
   ORDER BY c.valid_from DESC LIMIT 1
$$;

-- ---------------------------------------------------------------------------
-- 3) Altas, bajas y movimientos de personal (historial trazable)
-- ---------------------------------------------------------------------------
CREATE TABLE hr.employee_movements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id          uuid NOT NULL,
    movement_type        text NOT NULL CHECK (movement_type IN (
                           'alta','reingreso','baja_renuncia','baja_despido','baja_mutuo_acuerdo','baja_fin_contrato',
                           'ascenso','traslado','cambio_puesto','ajuste_salarial','cambio_jornada','cambio_contrato')),
    effective_date       date NOT NULL,
    -- situación anterior (la llena la base al aplicar) y nueva (la propone quien registra)
    prev_branch_id       uuid,
    prev_department_id   uuid,
    prev_position_id     uuid,
    prev_manager_employee_id uuid,
    prev_base_salary     core.money,
    prev_contract_type   text,
    prev_work_shift_type text,
    new_branch_id        uuid,
    new_department_id    uuid,
    new_position_id      uuid,
    new_manager_employee_id uuid,
    new_base_salary      core.money CHECK (new_base_salary IS NULL OR new_base_salary > 0),
    new_incentive_bonus  core.money CHECK (new_incentive_bonus IS NULL OR new_incentive_bonus >= 0),
    new_pay_frequency    text CHECK (new_pay_frequency IN ('semanal','quincenal','mensual','por_hora')),
    new_contract_type    text CHECK (new_contract_type IN ('indefinido','plazo_fijo','servicios_profesionales','medio_tiempo','por_turnos')),
    new_contract_end_date date,
    new_work_shift_type  text CHECK (new_work_shift_type IN ('diurna','mixta','nocturna')),
    new_weekly_hours     numeric(5,2) CHECK (new_weekly_hours IS NULL OR (new_weekly_hours > 0 AND new_weekly_hours <= 72)),
    reason               text,                       -- motivo (obligatorio en bajas)
    is_rehire_eligible   boolean,                    -- en bajas: ¿se puede recontratar?
    attachment_id        uuid,                       -- carta de renuncia, acta de despido, contrato, adenda
    approval_request_id  uuid,
    status               text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','applied','cancelled')),
    approved_at          timestamptz,
    applied_at           timestamptz,
    compensation_id      uuid,                       -- vigencia de pago creada al aplicar (si cambió el salario)
    cancel_reason        text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)        REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, prev_branch_id)     REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, prev_department_id) REFERENCES hr.departments (tenant_id, id),
    FOREIGN KEY (tenant_id, prev_position_id)   REFERENCES hr.job_positions (tenant_id, id),
    FOREIGN KEY (tenant_id, prev_manager_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, new_branch_id)      REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, new_department_id)  REFERENCES hr.departments (tenant_id, id),
    FOREIGN KEY (tenant_id, new_position_id)    REFERENCES hr.job_positions (tenant_id, id),
    FOREIGN KEY (tenant_id, new_manager_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)      REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, compensation_id)    REFERENCES hr.employee_compensation (tenant_id, id),
    CHECK (status NOT IN ('approved','applied') OR (approval_request_id IS NOT NULL AND approved_at IS NOT NULL)),
    CHECK (movement_type NOT LIKE 'baja%' OR (reason IS NOT NULL AND length(trim(reason)) > 0)),
    CHECK (status <> 'applied' OR movement_type NOT LIKE 'baja%' OR attachment_id IS NOT NULL),
    CHECK (status <> 'cancelled' OR cancel_reason IS NOT NULL),
    CHECK (movement_type <> 'ajuste_salarial' OR new_base_salary IS NOT NULL),
    CHECK (movement_type NOT IN ('ascenso','cambio_puesto') OR new_position_id IS NOT NULL),
    CHECK (movement_type <> 'traslado' OR new_branch_id IS NOT NULL OR new_department_id IS NOT NULL),
    CHECK (movement_type <> 'cambio_jornada' OR new_work_shift_type IS NOT NULL OR new_weekly_hours IS NOT NULL),
    CHECK (movement_type <> 'cambio_contrato' OR new_contract_type IS NOT NULL)
);
CREATE INDEX employee_movements_emp_idx ON hr.employee_movements (tenant_id, employee_id, effective_date);
ALTER TABLE hr.employee_compensation
  ADD CONSTRAINT employee_compensation_movement_fk FOREIGN KEY (tenant_id, employee_movement_id) REFERENCES hr.employee_movements (tenant_id, id);

CREATE OR REPLACE FUNCTION hr.fn_employee_movement_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e hr.employees%ROWTYPE; c hr.employee_compensation%ROWTYPE; v_comp uuid; v_pos hr.job_positions%ROWTYPE;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN
      RAISE EXCEPTION 'Solo se borran movimientos en borrador (este está %)', OLD.status USING ERRCODE = 'HR003';
    END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'INSERT' AND NEW.status NOT IN ('draft','approved') THEN
    RAISE EXCEPTION 'Un movimiento se registra en borrador o aprobado y luego se aplica' USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IN ('applied','cancelled') THEN
    RAISE EXCEPTION 'El movimiento está % y es inmutable (historial)', OLD.status USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'approved' AND NEW.status IN ('approved','applied')
     AND (to_jsonb(NEW) - ARRAY['status','applied_at','updated_at','attachment_id','compensation_id','prev_branch_id','prev_department_id',
                                'prev_position_id','prev_manager_employee_id','prev_base_salary','prev_contract_type','prev_work_shift_type'])
      <> (to_jsonb(OLD) - ARRAY['status','applied_at','updated_at','attachment_id','compensation_id','prev_branch_id','prev_department_id',
                                'prev_position_id','prev_manager_employee_id','prev_base_salary','prev_contract_type','prev_work_shift_type']) THEN
    RAISE EXCEPTION 'Un movimiento aprobado no cambia de datos: cancélelo y registre otro' USING ERRCODE = 'HR003';
  END IF;
  IF NEW.status IN ('approved','applied') AND (TG_OP = 'INSERT' OR OLD.status = 'draft') THEN
    PERFORM hr.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'El movimiento de personal');
    NEW.approved_at := COALESCE(NEW.approved_at, now());
  END IF;

  IF NEW.status = 'applied' AND (TG_OP = 'INSERT' OR OLD.status <> 'applied') THEN
    SELECT * INTO e FROM hr.employees WHERE tenant_id = NEW.tenant_id AND id = NEW.employee_id FOR UPDATE;
    IF NEW.movement_type = 'reingreso' AND e.employee_status <> 'terminated' THEN
      RAISE EXCEPTION 'Solo reingresa un colaborador dado de baja' USING ERRCODE = 'HR003';
    END IF;
    IF NEW.movement_type NOT IN ('alta','reingreso') AND e.employee_status = 'terminated' THEN
      RAISE EXCEPTION 'El colaborador está dado de baja: primero registre un reingreso' USING ERRCODE = 'HR003';
    END IF;
    IF NEW.new_position_id IS NOT NULL THEN
      SELECT * INTO v_pos FROM hr.job_positions WHERE tenant_id = NEW.tenant_id AND id = NEW.new_position_id;
      IF v_pos.status <> 'active' THEN
        RAISE EXCEPTION 'El puesto % no está activo', v_pos.title USING ERRCODE = 'HR003';
      END IF;
    END IF;
    -- foto de la situación anterior
    NEW.prev_branch_id := e.branch_id;       NEW.prev_department_id := e.department_id;
    NEW.prev_position_id := e.position_id;   NEW.prev_manager_employee_id := e.manager_employee_id;
    NEW.prev_base_salary := e.base_salary;   NEW.prev_contract_type := e.contract_type;
    NEW.prev_work_shift_type := e.work_shift_type;
    NEW.applied_at := now();

    IF NEW.movement_type LIKE 'baja%' THEN
      UPDATE hr.employees SET employee_status = 'terminated', termination_date = NEW.effective_date
       WHERE tenant_id = NEW.tenant_id AND id = NEW.employee_id;
      UPDATE hr.employee_compensation SET valid_to = NEW.effective_date
       WHERE tenant_id = NEW.tenant_id AND employee_id = NEW.employee_id AND valid_to IS NULL AND valid_from <= NEW.effective_date;
    ELSE
      UPDATE hr.employees SET
             employee_status   = CASE WHEN NEW.movement_type IN ('alta','reingreso') THEN 'active' ELSE employee_status END,
             hire_date         = CASE WHEN NEW.movement_type IN ('alta','reingreso') THEN NEW.effective_date ELSE hire_date END,
             termination_date  = CASE WHEN NEW.movement_type IN ('alta','reingreso') THEN NULL ELSE termination_date END,
             branch_id         = COALESCE(NEW.new_branch_id, branch_id),
             position_id       = COALESCE(NEW.new_position_id, position_id),
             department_id     = COALESCE(NEW.new_department_id,
                                          (SELECT department_id FROM hr.job_positions WHERE tenant_id = NEW.tenant_id AND id = NEW.new_position_id),
                                          department_id),
             role_title        = COALESCE((SELECT title FROM hr.job_positions WHERE tenant_id = NEW.tenant_id AND id = NEW.new_position_id), role_title),
             manager_employee_id = COALESCE(NEW.new_manager_employee_id, manager_employee_id),
             contract_type     = COALESCE(NEW.new_contract_type, contract_type),
             contract_end_date = CASE WHEN NEW.new_contract_type IS NOT NULL THEN NEW.new_contract_end_date ELSE contract_end_date END,
             work_shift_type   = COALESCE(NEW.new_work_shift_type, work_shift_type),
             weekly_hours      = COALESCE(NEW.new_weekly_hours, weekly_hours)
       WHERE tenant_id = NEW.tenant_id AND id = NEW.employee_id;
      -- nueva vigencia de pago cuando cambia el salario (valida la banda del puesto nuevo: HR004)
      IF NEW.new_base_salary IS NOT NULL OR NEW.new_incentive_bonus IS NOT NULL OR NEW.new_pay_frequency IS NOT NULL THEN
        c := hr.current_compensation(NEW.employee_id, NEW.effective_date);
        INSERT INTO hr.employee_compensation (tenant_id, employee_id, valid_from, base_salary, incentive_bonus, pay_frequency, hourly_rate,
               payment_method, recurring_concepts, employee_movement_id, approval_request_id)
        VALUES (NEW.tenant_id, NEW.employee_id, NEW.effective_date,
                COALESCE(NEW.new_base_salary, c.base_salary, e.base_salary, 0),
                COALESCE(NEW.new_incentive_bonus, c.incentive_bonus, 250),
                COALESCE(NEW.new_pay_frequency, c.pay_frequency, 'mensual'),
                c.hourly_rate, COALESCE(c.payment_method, 'deposito'), COALESCE(c.recurring_concepts, '[]'::jsonb),
                NEW.id, NEW.approval_request_id)
        RETURNING id INTO v_comp;
        NEW.compensation_id := v_comp;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_employee_movement_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.employee_movements
  FOR EACH ROW EXECUTE FUNCTION hr.fn_employee_movement_guard();

-- ---------------------------------------------------------------------------
-- 4) Turnos reutilizables, horarios y asistencia
-- ---------------------------------------------------------------------------
CREATE TABLE hr.shift_templates (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code                   text NOT NULL,
    name                   text NOT NULL,
    shift_kind             text NOT NULL CHECK (shift_kind IN ('apertura','cierre','cocina','barra','servicio','limpieza','administrativo','evento','otro')),
    branch_id              uuid,
    department_id          uuid,
    start_time             time NOT NULL,
    end_time               time NOT NULL,             -- si es menor o igual al inicio, termina al día siguiente
    break_minutes          integer NOT NULL DEFAULT 0 CHECK (break_minutes BETWEEN 0 AND 240),
    late_tolerance_minutes integer NOT NULL DEFAULT 5 CHECK (late_tolerance_minutes BETWEEN 0 AND 120),
    work_shift_type        text CHECK (work_shift_type IN ('diurna','mixta','nocturna')),
    expected_hours         numeric(5,2) GENERATED ALWAYS AS (
                             round((extract(epoch FROM (end_time - start_time)) / 3600.0
                                    + CASE WHEN end_time <= start_time THEN 24 ELSE 0 END - break_minutes / 60.0)::numeric, 2)) STORED,
    is_active              boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, branch_id)     REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, department_id) REFERENCES hr.departments (tenant_id, id)
);

ALTER TABLE hr.shift_schedules
  ADD COLUMN shift_template_id uuid,
  ADD COLUMN department_id     uuid,
  ADD COLUMN position_id       uuid,
  ADD COLUMN break_minutes     integer NOT NULL DEFAULT 0 CHECK (break_minutes BETWEEN 0 AND 240),
  ADD COLUMN status            text NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','published','swapped','cancelled')),
  ADD CONSTRAINT shift_schedules_template_fk FOREIGN KEY (tenant_id, shift_template_id) REFERENCES hr.shift_templates (tenant_id, id),
  ADD CONSTRAINT shift_schedules_department_fk FOREIGN KEY (tenant_id, department_id) REFERENCES hr.departments (tenant_id, id),
  ADD CONSTRAINT shift_schedules_position_fk FOREIGN KEY (tenant_id, position_id) REFERENCES hr.job_positions (tenant_id, id);
CREATE INDEX shift_schedules_emp_date_idx ON hr.shift_schedules (tenant_id, employee_id, work_date);

ALTER TABLE hr.attendance_punches
  ADD COLUMN shift_schedule_id uuid,
  ADD CONSTRAINT attendance_punches_schedule_fk FOREIGN KEY (tenant_id, shift_schedule_id) REFERENCES hr.shift_schedules (tenant_id, id);

-- Programa un turno desde una plantilla, en la zona horaria del negocio
CREATE OR REPLACE FUNCTION hr.schedule_shift(p_employee uuid, p_template uuid, p_date date, p_branch uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE t hr.shift_templates%ROWTYPE; v_tz text; v_id uuid; v_start timestamptz; v_end timestamptz; v_emp hr.employees%ROWTYPE;
BEGIN
  SELECT * INTO t FROM hr.shift_templates WHERE tenant_id = platform.current_tenant_id() AND id = p_template AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Plantilla de turno inexistente o inactiva' USING ERRCODE = 'HR003'; END IF;
  SELECT * INTO v_emp FROM hr.employees WHERE tenant_id = t.tenant_id AND id = p_employee;
  IF v_emp.employee_status = 'terminated' THEN RAISE EXCEPTION 'No se programan turnos a colaboradores dados de baja' USING ERRCODE = 'HR003'; END IF;
  SELECT timezone INTO v_tz FROM platform.tenants WHERE id = t.tenant_id;
  v_start := (p_date + t.start_time) AT TIME ZONE COALESCE(v_tz, 'America/Guatemala');
  v_end   := ((p_date + CASE WHEN t.end_time <= t.start_time THEN 1 ELSE 0 END) + t.end_time) AT TIME ZONE COALESCE(v_tz, 'America/Guatemala');
  INSERT INTO hr.shift_schedules (tenant_id, employee_id, branch_id, work_date, planned_start, planned_end, role,
         shift_template_id, department_id, position_id, break_minutes, status)
  VALUES (t.tenant_id, p_employee, COALESCE(p_branch, t.branch_id, v_emp.branch_id), p_date, v_start, v_end, t.shift_kind,
          t.id, COALESCE(t.department_id, v_emp.department_id), v_emp.position_id, t.break_minutes, 'planned')
  RETURNING id INTO v_id;
  RETURN v_id;
END $$;

-- ---------------------------------------------------------------------------
-- 5) Vacaciones, ausencias, permisos y suspensiones
-- ---------------------------------------------------------------------------
CREATE TABLE hr.leave_types (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code                     text NOT NULL,
    name                     text NOT NULL,
    category                 text NOT NULL CHECK (category IN ('vacaciones','permiso_con_goce','permiso_sin_goce','incapacidad_igss',
                                                             'maternidad','paternidad','duelo','suspension_disciplinaria',
                                                             'ausencia_injustificada','otro')),
    is_paid                  boolean NOT NULL,          -- ¿el patrono paga el día?
    affects_provisions       boolean NOT NULL DEFAULT false,   -- ¿reduce la base de prestaciones?
    requires_document        boolean NOT NULL DEFAULT false,   -- constancia IGSS, acta, certificado
    deducts_vacation_balance boolean NOT NULL DEFAULT false,
    requires_human_approval  boolean NOT NULL DEFAULT false,   -- suspensiones: aprobación humana obligatoria
    max_days_per_event       numeric(6,2) CHECK (max_days_per_event IS NULL OR max_days_per_event > 0),
    pay_concept_id           uuid,                     -- concepto de descuento en planilla (DESC_AUSENCIA, DESC_SUSPENSION)
    legal_basis              text,
    is_active                boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, pay_concept_id) REFERENCES hr.pay_concepts (tenant_id, id),
    CHECK (NOT deducts_vacation_balance OR (is_paid AND category = 'vacaciones')),
    CHECK (category <> 'suspension_disciplinaria' OR (NOT is_paid AND requires_human_approval AND requires_document))
);

CREATE OR REPLACE FUNCTION hr.seed_guatemala_leave_types()
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v_t uuid := platform.current_tenant_id(); n integer;
BEGIN
  INSERT INTO hr.leave_types (tenant_id, code, name, category, is_paid, affects_provisions, requires_document,
         deducts_vacation_balance, requires_human_approval, max_days_per_event, legal_basis, pay_concept_id)
  SELECT v_t, x.code, x.name, x.cat, x.paid, x.prov, x.doc, x.vac, x.human, x.maxd, x.basis,
         (SELECT id FROM hr.pay_concepts pc WHERE pc.tenant_id = v_t AND pc.code = x.concept)
    FROM (VALUES
      ('VAC','Vacaciones anuales','vacaciones',true,false,false,true,false,NULL::numeric,'Código de Trabajo art. 130 (15 días hábiles)',NULL),
      ('PCG','Permiso con goce de salario','permiso_con_goce',true,false,false,false,false,NULL,'Código de Trabajo art. 61',NULL),
      ('PSG','Permiso sin goce de salario','permiso_sin_goce',false,true,false,false,false,NULL,NULL,'DESC_AUSENCIA'),
      ('IGSS','Incapacidad IGSS (suspensión por enfermedad o accidente)','incapacidad_igss',false,false,true,false,false,NULL,'Reglamento IGSS: el IGSS paga desde el 4.º día',NULL),
      ('MAT','Licencia de maternidad','maternidad',true,false,true,false,false,84,'Código de Trabajo art. 152',NULL),
      ('PAT','Licencia de paternidad','paternidad',true,false,false,false,false,2,'Código de Trabajo art. 61',NULL),
      ('DUELO','Duelo','duelo',true,false,false,false,false,3,'Código de Trabajo art. 61',NULL),
      ('SUSP','Suspensión disciplinaria','suspension_disciplinaria',false,true,true,false,true,8,'Reglamento interior de trabajo','DESC_SUSPENSION'),
      ('AUS','Ausencia injustificada','ausencia_injustificada',false,true,false,false,false,NULL,NULL,'DESC_AUSENCIA')
    ) AS x(code, name, cat, paid, prov, doc, vac, human, maxd, basis, concept)
  ON CONFLICT (tenant_id, code) DO NOTHING;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- Saldo de vacaciones por año de servicio
CREATE TABLE hr.vacation_balances (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id        uuid NOT NULL,
    service_year       integer NOT NULL CHECK (service_year >= 1),
    period_start       date NOT NULL,
    period_end         date NOT NULL,
    days_entitled      numeric(6,2) NOT NULL DEFAULT 15 CHECK (days_entitled >= 0),   -- 15 días hábiles (referencia Guatemala)
    days_taken         numeric(6,2) NOT NULL DEFAULT 0 CHECK (days_taken >= 0),       -- lo mantiene la base desde las ausencias aprobadas
    days_paid_out      numeric(6,2) NOT NULL DEFAULT 0 CHECK (days_paid_out >= 0),    -- pagados en liquidación
    days_expired       numeric(6,2) NOT NULL DEFAULT 0 CHECK (days_expired >= 0),
    days_adjusted      numeric(6,2) NOT NULL DEFAULT 0,
    days_available     numeric(6,2) GENERATED ALWAYS AS (days_entitled + days_adjusted - days_taken - days_paid_out - days_expired) STORED,
    status             text NOT NULL DEFAULT 'open' CHECK (status IN ('open','closed')),
    notes              text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, employee_id, service_year),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    CHECK (period_end > period_start),
    CHECK (days_entitled + days_adjusted - days_taken - days_paid_out - days_expired >= 0)
);

-- Crea los años de servicio desde la fecha de ingreso hasta la fecha indicada
CREATE OR REPLACE FUNCTION hr.ensure_vacation_years(p_employee uuid, p_as_of date DEFAULT CURRENT_DATE, p_days numeric DEFAULT 15)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE e hr.employees%ROWTYPE; y integer := 1; n integer := 0; v_start date;
BEGIN
  SELECT * INTO e FROM hr.employees WHERE tenant_id = platform.current_tenant_id() AND id = p_employee;
  IF e.hire_date IS NULL THEN RETURN 0; END IF;
  LOOP
    v_start := (e.hire_date + make_interval(years => y - 1))::date;
    EXIT WHEN v_start > p_as_of;
    INSERT INTO hr.vacation_balances (tenant_id, employee_id, service_year, period_start, period_end, days_entitled)
    VALUES (e.tenant_id, e.id, y, v_start, (e.hire_date + make_interval(years => y))::date - 1, p_days)
    ON CONFLICT (tenant_id, employee_id, service_year) DO NOTHING;
    IF FOUND THEN n := n + 1; END IF;
    y := y + 1;
  END LOOP;
  RETURN n;
END $$;

CREATE TABLE hr.leave_requests (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id            uuid NOT NULL,
    leave_type_id          uuid NOT NULL,
    date_from              date NOT NULL,
    date_to                date NOT NULL,
    days_count             numeric(6,2),              -- si se omite: días laborables (lunes a sábado) o horas / 8
    hours_count            numeric(6,2) CHECK (hours_count IS NULL OR (hours_count > 0 AND hours_count <= 24)),
    reason                 text,
    status                 text NOT NULL DEFAULT 'pending' CHECK (status IN ('draft','pending','approved','rejected','cancelled')),
    requested_at           timestamptz NOT NULL DEFAULT now(),
    approved_by_employee_id uuid,
    approved_at            timestamptz,
    approval_request_id    uuid,
    rejection_reason       text,
    attachment_id          uuid,                       -- constancia IGSS, acta disciplinaria, certificado
    document_reference     text,                       -- número de constancia o de acta
    vacation_balance_id    uuid,                       -- año de servicio del que se descuentan las vacaciones
    payroll_run_id         uuid,                       -- planilla en la que se descontó o pagó
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)            REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, leave_type_id)          REFERENCES hr.leave_types (tenant_id, id),
    FOREIGN KEY (tenant_id, approved_by_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id)    REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)          REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, vacation_balance_id)    REFERENCES hr.vacation_balances (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_run_id)         REFERENCES hr.payroll_runs (tenant_id, id),
    CHECK (date_to >= date_from),
    CHECK (days_count IS NULL OR days_count > 0),
    CHECK (hours_count IS NULL OR date_from = date_to),
    CHECK (status <> 'rejected' OR rejection_reason IS NOT NULL),
    CHECK (status <> 'approved' OR approved_at IS NOT NULL)
);
CREATE INDEX leave_requests_emp_idx ON hr.leave_requests (tenant_id, employee_id, date_from);
CREATE INDEX leave_requests_status_idx ON hr.leave_requests (tenant_id, status) WHERE status IN ('pending','approved');

CREATE OR REPLACE FUNCTION hr.fn_leave_request_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE lt hr.leave_types%ROWTYPE; v_bal uuid; v_run_status text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status NOT IN ('draft','pending') THEN
      RAISE EXCEPTION 'Una ausencia % no se borra: se cancela', OLD.status USING ERRCODE = 'HR003';
    END IF;
    RETURN OLD;
  END IF;
  SELECT * INTO lt FROM hr.leave_types WHERE tenant_id = NEW.tenant_id AND id = NEW.leave_type_id;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status IN ('rejected','cancelled') THEN
      RAISE EXCEPTION 'La solicitud está % y es inmutable', OLD.status USING ERRCODE = 'HR003';
    END IF;
    IF OLD.status = 'approved' THEN
      IF (to_jsonb(NEW) - ARRAY['status','payroll_run_id','updated_at','attachment_id','document_reference'])
         <> (to_jsonb(OLD) - ARRAY['status','payroll_run_id','updated_at','attachment_id','document_reference'])
         OR NEW.status NOT IN ('approved','cancelled') THEN
        RAISE EXCEPTION 'Una ausencia aprobada solo se cancela' USING ERRCODE = 'HR003';
      END IF;
      IF NEW.status = 'cancelled' AND OLD.payroll_run_id IS NOT NULL THEN
        SELECT status INTO v_run_status FROM hr.payroll_runs WHERE tenant_id = OLD.tenant_id AND id = OLD.payroll_run_id;
        IF v_run_status IN ('approved','paid') THEN
          RAISE EXCEPTION 'La ausencia ya se aplicó en una planilla %', v_run_status USING ERRCODE = 'HR003';
        END IF;
      END IF;
      RETURN NEW;
    END IF;
  END IF;
  -- valores por defecto
  IF NEW.days_count IS NULL THEN
    NEW.days_count := CASE WHEN NEW.hours_count IS NOT NULL THEN round(NEW.hours_count / 8, 2)
                           ELSE hr.working_days(NEW.date_from, NEW.date_to) END;
    IF NEW.days_count = 0 THEN NEW.days_count := NULL; END IF;   -- solo domingos: lo rechaza el CHECK de abajo
  END IF;
  IF NEW.days_count IS NULL THEN
    RAISE EXCEPTION 'El periodo no tiene días laborables' USING ERRCODE = 'HR003';
  END IF;
  IF lt.max_days_per_event IS NOT NULL AND NEW.days_count > lt.max_days_per_event THEN
    RAISE EXCEPTION '% admite hasta % días por evento', lt.name, lt.max_days_per_event USING ERRCODE = 'HR003';
  END IF;
  -- traslapes con otras ausencias vigentes del mismo colaborador
  IF NEW.status IN ('pending','approved') AND EXISTS (
       SELECT 1 FROM hr.leave_requests r WHERE r.tenant_id = NEW.tenant_id AND r.employee_id = NEW.employee_id AND r.id <> NEW.id
          AND r.status IN ('pending','approved') AND r.date_from <= NEW.date_to AND r.date_to >= NEW.date_from) THEN
    RAISE EXCEPTION 'La ausencia se traslapa con otra solicitud pendiente o aprobada' USING ERRCODE = 'HR007';
  END IF;
  IF NEW.status = 'approved' THEN
    IF NEW.approved_by_employee_id = NEW.employee_id THEN
      RAISE EXCEPTION 'Nadie aprueba su propia ausencia' USING ERRCODE = 'HR006';
    END IF;
    IF lt.requires_human_approval OR NEW.approved_by_employee_id IS NULL THEN
      PERFORM hr.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, lt.name);
    END IF;
    IF lt.requires_document AND NEW.attachment_id IS NULL THEN
      RAISE EXCEPTION '% requiere documento de respaldo (constancia o acta)', lt.name USING ERRCODE = 'HR005';
    END IF;
    NEW.approved_at := COALESCE(NEW.approved_at, now());
    IF lt.deducts_vacation_balance AND NEW.vacation_balance_id IS NULL THEN
      PERFORM hr.ensure_vacation_years(NEW.employee_id, NEW.date_from);
      SELECT b.id INTO v_bal FROM hr.vacation_balances b
       WHERE b.tenant_id = NEW.tenant_id AND b.employee_id = NEW.employee_id AND b.status = 'open'
         AND b.period_start <= NEW.date_from AND b.days_available >= NEW.days_count
       ORDER BY b.service_year LIMIT 1;
      IF v_bal IS NULL THEN
        RAISE EXCEPTION 'Saldo de vacaciones insuficiente para % días', NEW.days_count USING ERRCODE = 'HR008';
      END IF;
      NEW.vacation_balance_id := v_bal;
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_leave_request_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.leave_requests
  FOR EACH ROW EXECUTE FUNCTION hr.fn_leave_request_guard();

-- Mantiene days_taken del año de servicio
CREATE OR REPLACE FUNCTION hr.fn_leave_request_after()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_bal uuid; v_t uuid;
BEGIN
  FOR v_t, v_bal IN
    SELECT x.t, x.b FROM (VALUES (CASE WHEN TG_OP <> 'INSERT' THEN OLD.tenant_id END, CASE WHEN TG_OP <> 'INSERT' THEN OLD.vacation_balance_id END),
                                 (CASE WHEN TG_OP <> 'DELETE' THEN NEW.tenant_id END, CASE WHEN TG_OP <> 'DELETE' THEN NEW.vacation_balance_id END)) x(t, b)
     WHERE x.b IS NOT NULL
  LOOP
    UPDATE hr.vacation_balances vb SET days_taken = COALESCE((
             SELECT sum(r.days_count) FROM hr.leave_requests r
              WHERE r.tenant_id = v_t AND r.vacation_balance_id = v_bal AND r.status = 'approved'), 0)
     WHERE vb.tenant_id = v_t AND vb.id = v_bal;
  END LOOP;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_leave_request_after AFTER INSERT OR UPDATE OR DELETE ON hr.leave_requests
  FOR EACH ROW EXECUTE FUNCTION hr.fn_leave_request_after();

-- Estado del colaborador a una fecha según ausencias aprobadas (suspendido / de licencia / activo)
CREATE OR REPLACE FUNCTION hr.refresh_employee_status(p_date date DEFAULT CURRENT_DATE)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  WITH s AS (
    SELECT e.id,
           CASE WHEN bool_or(lt.category = 'suspension_disciplinaria') THEN 'suspended'
                WHEN count(r.id) > 0 THEN 'on_leave'
                ELSE 'active' END AS new_status
      FROM hr.employees e
      LEFT JOIN hr.leave_requests r ON r.tenant_id = e.tenant_id AND r.employee_id = e.id AND r.status = 'approved'
                                   AND p_date BETWEEN r.date_from AND r.date_to
      LEFT JOIN hr.leave_types lt ON lt.tenant_id = r.tenant_id AND lt.id = r.leave_type_id
     WHERE e.tenant_id = platform.current_tenant_id() AND e.employee_status <> 'terminated'
     GROUP BY e.id
  )
  UPDATE hr.employees e SET employee_status = s.new_status
    FROM s WHERE e.tenant_id = platform.current_tenant_id() AND e.id = s.id AND e.employee_status <> s.new_status;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- ---------------------------------------------------------------------------
-- 6) Planilla: desglose por concepto, cuentas contables y provisiones
-- ---------------------------------------------------------------------------
CREATE TABLE hr.payroll_line_details (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    payroll_line_id    uuid NOT NULL,
    payroll_run_id     uuid NOT NULL,
    employee_id        uuid NOT NULL,
    concept_id         uuid NOT NULL,
    quantity           numeric(10,2),               -- días u horas
    rate               numeric(12,4),               -- tarifa diaria/horaria o % aplicado
    base_amount        core.money,                  -- base de cálculo (IGSS, provisiones)
    amount             core.money NOT NULL CHECK (amount >= 0),
    debit_account_id   uuid,                        -- por defecto, la del concepto
    credit_account_id  uuid,
    leave_request_id   uuid,                        -- ausencia o suspensión que origina el descuento
    labor_provision_id uuid,                        -- provisión de acct.labor_provisions que respalda esta línea
    journal_entry_id   uuid,
    notes              text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_line_id)   REFERENCES hr.payroll_lines (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, payroll_run_id, employee_id) REFERENCES hr.payroll_lines (tenant_id, payroll_run_id, employee_id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, employee_id)       REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, concept_id)        REFERENCES hr.pay_concepts (tenant_id, id),
    FOREIGN KEY (tenant_id, debit_account_id)  REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, credit_account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, leave_request_id)  REFERENCES hr.leave_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, labor_provision_id) REFERENCES acct.labor_provisions (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id)  REFERENCES acct.journal_entries (tenant_id, id),
    CHECK (debit_account_id IS NULL OR credit_account_id IS NULL OR debit_account_id <> credit_account_id)
);
CREATE UNIQUE INDEX payroll_line_details_uq ON hr.payroll_line_details (tenant_id, payroll_line_id, concept_id, leave_request_id) NULLS NOT DISTINCT;
CREATE INDEX payroll_line_details_run_idx ON hr.payroll_line_details (tenant_id, payroll_run_id);

CREATE OR REPLACE FUNCTION hr.fn_payroll_detail_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_status text; c hr.pay_concepts%ROWTYPE; v_t uuid; v_run uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN v_t := OLD.tenant_id; v_run := OLD.payroll_run_id; ELSE v_t := NEW.tenant_id; v_run := NEW.payroll_run_id; END IF;
  SELECT status INTO v_status FROM hr.payroll_runs WHERE tenant_id = v_t AND id = v_run;
  IF TG_OP = 'UPDATE' AND (to_jsonb(NEW) - ARRAY['journal_entry_id','labor_provision_id','updated_at'])
                        = (to_jsonb(OLD) - ARRAY['journal_entry_id','labor_provision_id','updated_at']) THEN
    RETURN NEW;    -- solo enlaces a póliza o provisión
  END IF;
  IF v_status IS NOT NULL AND v_status NOT IN ('draft','pending_approval') THEN
    RAISE EXCEPTION 'La planilla está %: su desglose no se modifica', v_status USING ERRCODE = 'HR009';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  SELECT * INTO c FROM hr.pay_concepts WHERE tenant_id = NEW.tenant_id AND id = NEW.concept_id;
  NEW.debit_account_id  := COALESCE(NEW.debit_account_id, c.debit_account_id);
  NEW.credit_account_id := COALESCE(NEW.credit_account_id, c.credit_account_id);
  IF NEW.payroll_line_id IS NULL THEN
    SELECT id INTO NEW.payroll_line_id FROM hr.payroll_lines WHERE tenant_id = NEW.tenant_id AND payroll_run_id = NEW.payroll_run_id AND employee_id = NEW.employee_id;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_payroll_detail_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.payroll_line_details
  FOR EACH ROW EXECUTE FUNCTION hr.fn_payroll_detail_guard();

-- Las columnas resumen de hr.payroll_lines (v1) y los totales de la planilla se recalculan desde el desglose
CREATE OR REPLACE FUNCTION hr.recompute_payroll_line(p_tenant uuid, p_line uuid)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_run uuid;
BEGIN
  UPDATE hr.payroll_lines pl SET
         base_salary      = COALESCE(s.base_salary, 0),      extra_shifts     = COALESCE(s.extra_shifts, 0),
         incentive_bonus  = COALESCE(s.incentive_bonus, 0),  tips             = COALESCE(s.tips, 0),
         other_income     = COALESCE(s.other_income, 0),     igss_employee    = COALESCE(s.igss_employee, 0),
         isr_withheld     = COALESCE(s.isr_withheld, 0),     loan_deduction   = COALESCE(s.loan_deduction, 0),
         other_deductions = COALESCE(s.other_deductions, 0), igss_employer    = COALESCE(s.igss_employer, 0),
         irtra_intecap    = COALESCE(s.irtra_intecap, 0)
    FROM (SELECT sum(d.amount) FILTER (WHERE c.payroll_line_field = 'base_salary')      AS base_salary,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'extra_shifts')     AS extra_shifts,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'incentive_bonus')  AS incentive_bonus,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'tips')             AS tips,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'other_income')     AS other_income,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'igss_employee')    AS igss_employee,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'isr_withheld')     AS isr_withheld,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'loan_deduction')   AS loan_deduction,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'other_deductions') AS other_deductions,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'igss_employer')    AS igss_employer,
                 sum(d.amount) FILTER (WHERE c.payroll_line_field = 'irtra_intecap')    AS irtra_intecap
            FROM hr.payroll_line_details d
            JOIN hr.pay_concepts c ON c.tenant_id = d.tenant_id AND c.id = d.concept_id
           WHERE d.tenant_id = p_tenant AND d.payroll_line_id = p_line) s
   WHERE pl.tenant_id = p_tenant AND pl.id = p_line
  RETURNING pl.payroll_run_id INTO v_run;
  IF v_run IS NULL THEN RETURN; END IF;
  UPDATE hr.payroll_runs r SET
         total_gross      = t.gross, total_deductions = t.ded, total_net = t.net,
         total_employer_cost = t.gross + t.employer + COALESCE((
             SELECT sum(d.amount) FROM hr.payroll_line_details d JOIN hr.pay_concepts c ON c.tenant_id = d.tenant_id AND c.id = d.concept_id
              WHERE d.tenant_id = p_tenant AND d.payroll_run_id = v_run AND c.concept_kind = 'provision'), 0)
    FROM (SELECT sum(gross_pay) AS gross, sum(igss_employee + isr_withheld + loan_deduction + other_deductions) AS ded,
                 sum(net_pay) AS net, sum(igss_employer + irtra_intecap) AS employer
            FROM hr.payroll_lines WHERE tenant_id = p_tenant AND payroll_run_id = v_run) t
   WHERE r.tenant_id = p_tenant AND r.id = v_run;
END $$;

CREATE OR REPLACE FUNCTION hr.fn_payroll_detail_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND (to_jsonb(NEW) - ARRAY['journal_entry_id','labor_provision_id','updated_at'])
                        = (to_jsonb(OLD) - ARRAY['journal_entry_id','labor_provision_id','updated_at']) THEN
    RETURN NULL;
  END IF;
  IF TG_OP <> 'INSERT' THEN PERFORM hr.recompute_payroll_line(OLD.tenant_id, OLD.payroll_line_id); END IF;
  IF TG_OP <> 'DELETE' AND (TG_OP = 'INSERT' OR NEW.payroll_line_id <> OLD.payroll_line_id) THEN
    PERFORM hr.recompute_payroll_line(NEW.tenant_id, NEW.payroll_line_id);
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_payroll_detail_after AFTER INSERT OR UPDATE OR DELETE ON hr.payroll_line_details
  FOR EACH ROW EXECUTE FUNCTION hr.fn_payroll_detail_after();

-- Aprobación de planilla: pasar a aprobada o pagada exige aprobación humana (payroll_payment)
CREATE OR REPLACE FUNCTION hr.fn_payroll_run_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_missing text;
BEGIN
  IF NEW.status IN ('approved','paid') AND OLD.status IN ('draft','pending_approval') THEN
    PERFORM hr.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'La planilla');
    -- no se aprueba una planilla que no se puede contabilizar
    SELECT string_agg(DISTINCT c.code, ', ') INTO v_missing
      FROM hr.payroll_line_details d JOIN hr.pay_concepts c ON c.tenant_id = d.tenant_id AND c.id = d.concept_id
     WHERE d.tenant_id = NEW.tenant_id AND d.payroll_run_id = NEW.id AND d.amount > 0
       AND (d.debit_account_id IS NULL OR d.credit_account_id IS NULL);
    IF v_missing IS NOT NULL THEN
      RAISE EXCEPTION 'Conceptos sin cuenta contable: %', v_missing USING ERRCODE = 'HR009';
    END IF;
  END IF;
  IF OLD.status = 'paid' AND NEW.status <> 'paid' THEN
    RAISE EXCEPTION 'Una planilla pagada no cambia de estado' USING ERRCODE = 'HR003';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_payroll_run_guard BEFORE UPDATE OF status ON hr.payroll_runs
  FOR EACH ROW EXECUTE FUNCTION hr.fn_payroll_run_guard();

-- Arma las líneas y el desglose de una planilla ordinaria desde la compensación vigente,
-- las ausencias sin goce aprobadas y los conceptos del negocio (tasas configurables).
-- ISR, horas extra, comisiones y anticipos se agregan como detalle manual.
CREATE OR REPLACE FUNCTION hr.build_payroll(p_run_id uuid)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
  r hr.payroll_runs%ROWTYPE; e record; cmp hr.employee_compensation%ROWTYPE; lv record; rc jsonb;
  v_factor numeric; v_days_period numeric; v_worked numeric; v_line uuid; v_daily numeric; v_n integer := 0;
  v_igss_base numeric; v_prov_base numeric; v_absence numeric; c hr.pay_concepts%ROWTYPE; v_amt numeric; v_q numeric;
BEGIN
  SELECT * INTO r FROM hr.payroll_runs WHERE tenant_id = platform.current_tenant_id() AND id = p_run_id;
  IF NOT FOUND OR r.status NOT IN ('draft','pending_approval') THEN
    RAISE EXCEPTION 'La planilla no existe o no está en borrador' USING ERRCODE = 'HR009';
  END IF;
  IF r.frequency NOT IN ('mensual','quincenal','semanal') THEN
    RAISE EXCEPTION 'build_payroll arma planillas ordinarias; Bono 14 y aguinaldo se cargan con su concepto' USING ERRCODE = 'HR009';
  END IF;
  v_factor := CASE r.frequency WHEN 'mensual' THEN 1 WHEN 'quincenal' THEN 0.5 ELSE 12.0 / 52 END;
  v_days_period := CASE r.frequency WHEN 'mensual' THEN 30 WHEN 'quincenal' THEN 15 ELSE 7 END;
  FOR e IN SELECT * FROM hr.employees em
            WHERE em.tenant_id = r.tenant_id AND em.hire_date IS NOT NULL AND em.hire_date <= r.period_to
              AND (em.termination_date IS NULL OR em.termination_date >= r.period_from)
              AND em.contract_type <> 'servicios_profesionales'
            ORDER BY em.full_name LOOP
    cmp := hr.current_compensation(e.id, LEAST(r.period_to, COALESCE(e.termination_date, r.period_to)));
    CONTINUE WHEN cmp.id IS NULL OR cmp.pay_frequency = 'por_hora';
    -- días trabajados del periodo (convención de 30 días por mes)
    IF e.hire_date <= r.period_from AND (e.termination_date IS NULL OR e.termination_date >= r.period_to) THEN
      v_worked := v_days_period;
    ELSE
      v_worked := LEAST(v_days_period, (LEAST(r.period_to, COALESCE(e.termination_date, r.period_to))
                                        - GREATEST(r.period_from, e.hire_date) + 1));
    END IF;
    v_daily := round(cmp.base_salary / 30, 4);
    INSERT INTO hr.payroll_lines (tenant_id, payroll_run_id, employee_id, days_worked)
    VALUES (r.tenant_id, r.id, e.id, v_worked)
    ON CONFLICT (tenant_id, payroll_run_id, employee_id) DO UPDATE SET days_worked = EXCLUDED.days_worked
    RETURNING id INTO v_line;
    DELETE FROM hr.payroll_line_details WHERE tenant_id = r.tenant_id AND payroll_line_id = v_line;

    SELECT * INTO c FROM hr.pay_concepts WHERE tenant_id = r.tenant_id AND code = 'SALARIO' AND is_active;
    IF NOT FOUND THEN RAISE EXCEPTION 'Falta el concepto SALARIO (hr.seed_guatemala_pay_concepts)' USING ERRCODE = 'HR009'; END IF;
    INSERT INTO hr.payroll_line_details (tenant_id, payroll_line_id, payroll_run_id, employee_id, concept_id, quantity, rate, amount)
    VALUES (r.tenant_id, v_line, r.id, e.id, c.id, v_worked, v_daily, round(cmp.base_salary * v_factor * v_worked / v_days_period, 2));
    SELECT * INTO c FROM hr.pay_concepts WHERE tenant_id = r.tenant_id AND code = 'BONIF_INCENTIVO' AND is_active;
    IF FOUND AND cmp.incentive_bonus > 0 THEN
      INSERT INTO hr.payroll_line_details (tenant_id, payroll_line_id, payroll_run_id, employee_id, concept_id, quantity, amount)
      VALUES (r.tenant_id, v_line, r.id, e.id, c.id, v_worked, round(cmp.incentive_bonus * v_factor * v_worked / v_days_period, 2));
    END IF;
    -- conceptos recurrentes de la compensación
    FOR rc IN SELECT * FROM jsonb_array_elements(cmp.recurring_concepts) LOOP
      SELECT * INTO c FROM hr.pay_concepts WHERE tenant_id = r.tenant_id AND code = rc->>'code' AND is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'Concepto recurrente % inexistente', rc->>'code' USING ERRCODE = 'HR009'; END IF;
      INSERT INTO hr.payroll_line_details (tenant_id, payroll_line_id, payroll_run_id, employee_id, concept_id, amount, notes)
      VALUES (r.tenant_id, v_line, r.id, e.id, c.id, round((rc->>'amount')::numeric * v_factor, 2), 'Concepto recurrente');
    END LOOP;
    -- ausencias, permisos sin goce y suspensiones aprobadas dentro del periodo
    v_absence := 0;
    FOR lv IN SELECT lr.*, lt.pay_concept_id, lt.affects_provisions FROM hr.leave_requests lr
                JOIN hr.leave_types lt ON lt.tenant_id = lr.tenant_id AND lt.id = lr.leave_type_id
               WHERE lr.tenant_id = r.tenant_id AND lr.employee_id = e.id AND lr.status = 'approved' AND NOT lt.is_paid
                 AND lt.pay_concept_id IS NOT NULL AND lr.date_from <= r.period_to AND lr.date_to >= r.period_from
                 AND (lr.payroll_run_id IS NULL OR lr.payroll_run_id = r.id) LOOP
      v_q := CASE WHEN lv.date_from >= r.period_from AND lv.date_to <= r.period_to THEN lv.days_count
                  ELSE hr.working_days(GREATEST(lv.date_from, r.period_from), LEAST(lv.date_to, r.period_to)) END;
      v_amt := round(v_daily * v_q, 2);
      INSERT INTO hr.payroll_line_details (tenant_id, payroll_line_id, payroll_run_id, employee_id, concept_id, quantity, rate, amount, leave_request_id)
      VALUES (r.tenant_id, v_line, r.id, e.id, lv.pay_concept_id, v_q, v_daily, v_amt, lv.id);
      UPDATE hr.leave_requests SET payroll_run_id = r.id WHERE tenant_id = r.tenant_id AND id = lv.id;
      v_absence := v_absence + v_amt;
    END LOOP;
    -- bases: devengado afecto menos descuentos por ausencia (lo efectivamente ganado)
    SELECT COALESCE(sum(d.amount) FILTER (WHERE pc.is_igss_subject), 0) - v_absence,
           COALESCE(sum(d.amount) FILTER (WHERE pc.is_provision_base), 0) - v_absence
      INTO v_igss_base, v_prov_base
      FROM hr.payroll_line_details d JOIN hr.pay_concepts pc ON pc.tenant_id = d.tenant_id AND pc.id = d.concept_id
     WHERE d.tenant_id = r.tenant_id AND d.payroll_line_id = v_line;
    v_igss_base := GREATEST(v_igss_base, 0); v_prov_base := GREATEST(v_prov_base, 0);
    FOR c IN SELECT * FROM hr.pay_concepts WHERE tenant_id = r.tenant_id AND is_active AND calc_method = 'pct_of_base'
                AND concept_kind IN ('deduction','employer_contribution','provision') ORDER BY sort_order LOOP
      v_amt := round(CASE WHEN c.concept_kind = 'provision' THEN v_prov_base ELSE v_igss_base END * c.default_rate_pct / 100, 2);
      CONTINUE WHEN v_amt = 0;
      INSERT INTO hr.payroll_line_details (tenant_id, payroll_line_id, payroll_run_id, employee_id, concept_id, rate, base_amount, amount)
      VALUES (r.tenant_id, v_line, r.id, e.id, c.id, c.default_rate_pct,
              CASE WHEN c.concept_kind = 'provision' THEN v_prov_base ELSE v_igss_base END, v_amt);
    END LOOP;
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END $$;

-- Registra en acct.labor_provisions las provisiones del desglose y las enlaza (requiere módulo acct)
CREATE OR REPLACE FUNCTION hr.sync_labor_provisions(p_run_id uuid)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE d record; v_prov uuid; n integer := 0; r hr.payroll_runs%ROWTYPE;
BEGIN
  SELECT * INTO r FROM hr.payroll_runs WHERE tenant_id = platform.current_tenant_id() AND id = p_run_id;
  FOR d IN SELECT pd.*, pc.provision_type FROM hr.payroll_line_details pd
             JOIN hr.pay_concepts pc ON pc.tenant_id = pd.tenant_id AND pc.id = pd.concept_id
            WHERE pd.tenant_id = r.tenant_id AND pd.payroll_run_id = r.id AND pc.concept_kind = 'provision' AND pd.labor_provision_id IS NULL LOOP
    SELECT id INTO v_prov FROM acct.labor_provisions
     WHERE tenant_id = r.tenant_id AND employee_id = d.employee_id AND payroll_run_id = r.id AND provision_type = d.provision_type
       AND movement_type = 'accrual' AND status <> 'cancelled';
    IF v_prov IS NULL THEN
      INSERT INTO acct.labor_provisions (tenant_id, employee_id, payroll_run_id, period_month, provision_type, movement_type, base_amount, rate_pct, amount)
      VALUES (r.tenant_id, d.employee_id, r.id, date_trunc('month', r.period_to)::date, d.provision_type, 'accrual', d.base_amount, d.rate, d.amount)
      RETURNING id INTO v_prov;
    END IF;
    UPDATE hr.payroll_line_details SET labor_provision_id = v_prov WHERE tenant_id = r.tenant_id AND id = d.id;
    n := n + 1;
  END LOOP;
  RETURN n;
END $$;

-- Póliza de planilla en borrador: cada detalle aporta Debe a su cuenta de débito y Haber a su cuenta de crédito
-- (cuadra por construcción); se neta por cuenta. Requiere planilla aprobada y cuentas en todos los conceptos.
CREATE OR REPLACE FUNCTION hr.build_payroll_journal(p_run_id uuid, p_entry_date date DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE r hr.payroll_runs%ROWTYPE; v_entry uuid; v_missing text; l record; v_n integer := 0;
BEGIN
  SELECT * INTO r FROM hr.payroll_runs WHERE tenant_id = platform.current_tenant_id() AND id = p_run_id;
  IF NOT FOUND OR r.status NOT IN ('approved','paid') THEN
    RAISE EXCEPTION 'La póliza se prepara para planillas aprobadas' USING ERRCODE = 'HR009';
  END IF;
  SELECT id INTO v_entry FROM acct.journal_entries
   WHERE tenant_id = r.tenant_id AND source_table = 'hr.payroll_runs' AND source_id = r.id AND entry_type = 'planilla' AND status <> 'reversed';
  IF v_entry IS NOT NULL THEN RETURN v_entry; END IF;
  SELECT string_agg(DISTINCT c.code, ', ') INTO v_missing
    FROM hr.payroll_line_details d JOIN hr.pay_concepts c ON c.tenant_id = d.tenant_id AND c.id = d.concept_id
   WHERE d.tenant_id = r.tenant_id AND d.payroll_run_id = r.id AND d.amount > 0
     AND (d.debit_account_id IS NULL OR d.credit_account_id IS NULL);
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'Conceptos sin cuenta contable: %', v_missing USING ERRCODE = 'HR009';
  END IF;
  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description, source_table, source_id, payroll_run_id, approval_request_id)
  VALUES (r.tenant_id, 'planilla', COALESCE(p_entry_date, r.period_to),
          'Planilla ' || r.frequency || ' ' || to_char(r.period_from, 'DD/MM/YYYY') || ' – ' || to_char(r.period_to, 'DD/MM/YYYY'),
          'hr.payroll_runs', r.id, r.id, r.approval_request_id)
  RETURNING id INTO v_entry;
  FOR l IN
    SELECT account_id, sum(dr) - sum(cr) AS net FROM (
      SELECT debit_account_id AS account_id, amount AS dr, 0 AS cr FROM hr.payroll_line_details
       WHERE tenant_id = r.tenant_id AND payroll_run_id = r.id AND amount > 0
      UNION ALL
      SELECT credit_account_id, 0, amount FROM hr.payroll_line_details
       WHERE tenant_id = r.tenant_id AND payroll_run_id = r.id AND amount > 0) x
     GROUP BY account_id HAVING sum(dr) - sum(cr) <> 0
     ORDER BY sum(dr) - sum(cr) DESC, account_id
  LOOP
    v_n := v_n + 1;
    INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit)
    VALUES (r.tenant_id, v_entry, v_n, l.account_id, 'Planilla', GREATEST(l.net, 0), GREATEST(-l.net, 0));
  END LOOP;
  UPDATE hr.payroll_line_details SET journal_entry_id = v_entry WHERE tenant_id = r.tenant_id AND payroll_run_id = r.id;
  UPDATE acct.labor_provisions SET journal_entry_id = v_entry
   WHERE tenant_id = r.tenant_id AND payroll_run_id = r.id AND status = 'draft' AND journal_entry_id IS NULL
     AND id IN (SELECT labor_provision_id FROM hr.payroll_line_details WHERE tenant_id = r.tenant_id AND payroll_run_id = r.id);
  RETURN v_entry;
END $$;

-- ---------------------------------------------------------------------------
-- 7) Evaluaciones de desempeño: formatos, factores, ciclos, evaluaciones y respuestas
-- ---------------------------------------------------------------------------
CREATE TABLE hr.eval_templates (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code            text NOT NULL,
    version         integer NOT NULL DEFAULT 1 CHECK (version >= 1),
    name            text NOT NULL,
    template_type   text NOT NULL CHECK (template_type IN ('performance','probation','360')),
    description     text,
    scale_min       numeric(6,2) NOT NULL DEFAULT 0,
    scale_max       numeric(6,2) NOT NULL DEFAULT 100,     -- el puntaje total se expresa en esta escala
    rating_levels   jsonb NOT NULL DEFAULT '[{"min":90,"label":"Sobresaliente"},{"min":75,"label":"Cumple"},{"min":60,"label":"En desarrollo"},{"min":0,"label":"No cumple"}]'
                    CHECK (jsonb_typeof(rating_levels) = 'array'),   -- umbrales sobre 0–100
    status          text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','archived')),
    published_at    timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code, version),
    CHECK (scale_max > scale_min)
);

CREATE TABLE hr.eval_sections (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    template_id   uuid NOT NULL,
    name          text NOT NULL,                  -- Competencias, Objetivos, Valores
    description   text,
    sort_order    integer NOT NULL DEFAULT 1,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, template_id, id),
    FOREIGN KEY (tenant_id, template_id) REFERENCES hr.eval_templates (tenant_id, id) ON DELETE CASCADE
);

CREATE TABLE hr.eval_factors (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    template_id   uuid NOT NULL,
    section_id    uuid NOT NULL,
    code          text NOT NULL,
    name          text NOT NULL,                  -- Servicio al cliente, Puntualidad, Meta de ventas…
    description   text,
    factor_kind   text NOT NULL DEFAULT 'competencia' CHECK (factor_kind IN ('competencia','objetivo','valor','pregunta')),
    response_type text NOT NULL CHECK (response_type IN ('likert_1_5','numeric_0_100','yes_no','single_choice','multi_choice','text')),
    weight_pct    numeric(6,2) NOT NULL DEFAULT 0 CHECK (weight_pct >= 0 AND weight_pct <= 100),
    is_required   boolean NOT NULL DEFAULT true,
    max_selections integer CHECK (max_selections IS NULL OR max_selections >= 1),
    sort_order    integer NOT NULL DEFAULT 1,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, template_id, code),
    UNIQUE (tenant_id, template_id, id),
    FOREIGN KEY (tenant_id, template_id) REFERENCES hr.eval_templates (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, template_id, section_id) REFERENCES hr.eval_sections (tenant_id, template_id, id) ON DELETE CASCADE,
    CHECK (response_type <> 'text' OR weight_pct = 0),
    CHECK (max_selections IS NULL OR response_type = 'multi_choice')
);

CREATE TABLE hr.eval_factor_options (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    factor_id     uuid NOT NULL,
    label         text NOT NULL,
    score_pct     numeric(6,2) NOT NULL DEFAULT 0 CHECK (score_pct >= 0 AND score_pct <= 100),   -- puntaje 0–100 de la opción
    sort_order    integer NOT NULL DEFAULT 1,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, factor_id, id),
    UNIQUE (tenant_id, factor_id, label),
    FOREIGN KEY (tenant_id, factor_id) REFERENCES hr.eval_factors (tenant_id, id) ON DELETE CASCADE
);

-- Un formato activo no cambia de estructura; al activarse se validan pesos (100 %) y opciones
CREATE OR REPLACE FUNCTION hr.fn_eval_template_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_w numeric; v_bad text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Solo se borran formatos en borrador' USING ERRCODE = 'HR003'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'archived' THEN
    RAISE EXCEPTION 'Formato archivado: inmutable' USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'active' AND (NEW.status NOT IN ('active','archived')
       OR (to_jsonb(NEW) - ARRAY['status','updated_at']) <> (to_jsonb(OLD) - ARRAY['status','updated_at'])) THEN
    RAISE EXCEPTION 'Formato activo: cree una nueva versión para cambiarlo' USING ERRCODE = 'HR003';
  END IF;
  IF NEW.status = 'active' AND (TG_OP = 'INSERT' OR OLD.status = 'draft') THEN
    SELECT COALESCE(sum(weight_pct), 0) INTO v_w FROM hr.eval_factors
     WHERE tenant_id = NEW.tenant_id AND template_id = NEW.id AND response_type <> 'text';
    IF v_w <> 100 THEN
      RAISE EXCEPTION 'Los pesos de los factores suman % %% (deben sumar 100 %%)', v_w USING ERRCODE = 'HR010';
    END IF;
    SELECT string_agg(f.code, ', ') INTO v_bad FROM hr.eval_factors f
     WHERE f.tenant_id = NEW.tenant_id AND f.template_id = NEW.id AND f.response_type IN ('single_choice','multi_choice')
       AND (SELECT count(*) FROM hr.eval_factor_options o WHERE o.tenant_id = f.tenant_id AND o.factor_id = f.id) < 2;
    IF v_bad IS NOT NULL THEN
      RAISE EXCEPTION 'Factores de opción con menos de 2 opciones: %', v_bad USING ERRCODE = 'HR010';
    END IF;
    NEW.published_at := COALESCE(NEW.published_at, now());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_eval_template_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.eval_templates
  FOR EACH ROW EXECUTE FUNCTION hr.fn_eval_template_guard();

-- Secciones, factores y opciones solo se editan mientras el formato está en borrador
CREATE OR REPLACE FUNCTION hr.fn_eval_structure_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_t uuid; v_tpl uuid; v_status text; v_factor uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN v_t := OLD.tenant_id; ELSE v_t := NEW.tenant_id; END IF;
  IF TG_TABLE_NAME = 'eval_factor_options' THEN
    IF TG_OP = 'DELETE' THEN v_factor := OLD.factor_id; ELSE v_factor := NEW.factor_id; END IF;
    SELECT template_id INTO v_tpl FROM hr.eval_factors WHERE tenant_id = v_t AND id = v_factor;
  ELSIF TG_OP = 'DELETE' THEN v_tpl := OLD.template_id;
  ELSE v_tpl := NEW.template_id;
  END IF;
  SELECT status INTO v_status FROM hr.eval_templates WHERE tenant_id = v_t AND id = v_tpl;
  IF v_status IS NOT NULL AND v_status <> 'draft' THEN
    RAISE EXCEPTION 'El formato está %: su estructura no cambia', v_status USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_eval_sections_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.eval_sections
  FOR EACH ROW EXECUTE FUNCTION hr.fn_eval_structure_guard();
CREATE TRIGGER trg_eval_factors_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.eval_factors
  FOR EACH ROW EXECUTE FUNCTION hr.fn_eval_structure_guard();
CREATE TRIGGER trg_eval_factor_options_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.eval_factor_options
  FOR EACH ROW EXECUTE FUNCTION hr.fn_eval_structure_guard();

CREATE TABLE hr.performance_cycles (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code            text NOT NULL,                -- 2026-S1
    name            text NOT NULL,
    template_id     uuid NOT NULL,
    period_start    date NOT NULL,
    period_end      date NOT NULL,
    review_due_date date,
    status          text NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','open','closed','cancelled')),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, template_id) REFERENCES hr.eval_templates (tenant_id, id),
    CHECK (period_end >= period_start),
    CHECK (review_due_date IS NULL OR review_due_date >= period_start)
);

CREATE OR REPLACE FUNCTION hr.fn_performance_cycle_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  IF NEW.status = 'open' AND (TG_OP = 'INSERT' OR OLD.status <> 'open') THEN
    SELECT status INTO v_status FROM hr.eval_templates WHERE tenant_id = NEW.tenant_id AND id = NEW.template_id;
    IF v_status <> 'active' THEN
      RAISE EXCEPTION 'Un ciclo solo se abre con un formato activo (está %)', v_status USING ERRCODE = 'HR010';
    END IF;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IN ('closed','cancelled') THEN
    RAISE EXCEPTION 'Ciclo % cerrado', OLD.code USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'open' AND NEW.template_id <> OLD.template_id THEN
    RAISE EXCEPTION 'El formato de un ciclo abierto no cambia' USING ERRCODE = 'HR003';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_performance_cycle_guard BEFORE INSERT OR UPDATE ON hr.performance_cycles
  FOR EACH ROW EXECUTE FUNCTION hr.fn_performance_cycle_guard();

CREATE TABLE hr.performance_reviews (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    cycle_id              uuid NOT NULL,
    employee_id           uuid NOT NULL,
    evaluator_employee_id uuid NOT NULL,
    evaluator_role        text NOT NULL CHECK (evaluator_role IN ('manager','self','peer','subordinate')),
    status                text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','submitted','acknowledged','cancelled')),
    total_score           numeric(6,2),            -- ponderado, en la escala del formato (lo calcula la base)
    score_pct             numeric(6,2),            -- ponderado 0–100
    rating_label          text,                    -- nivel final según rating_levels del formato
    comments              text,
    strengths             text,
    improvement_areas     text,
    action_plan           text,
    employee_comments     text,
    submitted_at          timestamptz,
    acknowledged_at       timestamptz,             -- firma o acuse del colaborador
    attachment_id         uuid,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, cycle_id, employee_id, evaluator_employee_id, evaluator_role),
    FOREIGN KEY (tenant_id, cycle_id)              REFERENCES hr.performance_cycles (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)           REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, evaluator_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)         REFERENCES core.attachments (tenant_id, id),
    CHECK ((evaluator_role = 'self') = (evaluator_employee_id = employee_id)),
    CHECK (status NOT IN ('submitted','acknowledged') OR (submitted_at IS NOT NULL AND score_pct IS NOT NULL)),
    CHECK (status <> 'acknowledged' OR acknowledged_at IS NOT NULL)
);
CREATE INDEX performance_reviews_emp_idx ON hr.performance_reviews (tenant_id, employee_id);

CREATE TABLE hr.performance_review_answers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    review_id      uuid NOT NULL,
    factor_id      uuid NOT NULL,
    option_id      uuid,                          -- single_choice / multi_choice (una fila por opción elegida)
    numeric_value  numeric(6,2),                  -- likert 1–5 o 0–100
    bool_value     boolean,                       -- yes_no
    text_value     text,
    score_pct      numeric(6,2),                  -- puntaje 0–100 de la fila (lo calcula la base)
    comment        text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, review_id) REFERENCES hr.performance_reviews (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, factor_id) REFERENCES hr.eval_factors (tenant_id, id),
    FOREIGN KEY (tenant_id, factor_id, option_id) REFERENCES hr.eval_factor_options (tenant_id, factor_id, id),
    CHECK (num_nonnulls(option_id, numeric_value, bool_value, text_value) >= 1)
);
CREATE UNIQUE INDEX performance_review_answers_uq ON hr.performance_review_answers (tenant_id, review_id, factor_id, option_id) NULLS NOT DISTINCT;

CREATE OR REPLACE FUNCTION hr.fn_review_answer_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE rv hr.performance_reviews%ROWTYPE; f hr.eval_factors%ROWTYPE; v_tpl uuid; v_n integer; v_t uuid; v_review uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN v_t := OLD.tenant_id; v_review := OLD.review_id; ELSE v_t := NEW.tenant_id; v_review := NEW.review_id; END IF;
  SELECT * INTO rv FROM hr.performance_reviews WHERE tenant_id = v_t AND id = v_review;
  IF rv.status IS NOT NULL AND rv.status <> 'draft' THEN
    RAISE EXCEPTION 'La evaluación está %: sus respuestas no cambian', rv.status USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  SELECT template_id INTO v_tpl FROM hr.performance_cycles WHERE tenant_id = rv.tenant_id AND id = rv.cycle_id;
  SELECT * INTO f FROM hr.eval_factors WHERE tenant_id = NEW.tenant_id AND id = NEW.factor_id;
  IF f.template_id <> v_tpl THEN
    RAISE EXCEPTION 'El factor % no pertenece al formato del ciclo', f.code USING ERRCODE = 'HR011';
  END IF;
  CASE f.response_type
    WHEN 'likert_1_5' THEN
      IF NEW.numeric_value IS NULL OR NEW.numeric_value NOT IN (1,2,3,4,5) OR NEW.option_id IS NOT NULL OR NEW.bool_value IS NOT NULL THEN
        RAISE EXCEPTION '% espera un valor entero de 1 a 5', f.code USING ERRCODE = 'HR011'; END IF;
      NEW.score_pct := (NEW.numeric_value - 1) * 25;
    WHEN 'numeric_0_100' THEN
      IF NEW.numeric_value IS NULL OR NEW.numeric_value < 0 OR NEW.numeric_value > 100 OR NEW.option_id IS NOT NULL THEN
        RAISE EXCEPTION '% espera un valor de 0 a 100', f.code USING ERRCODE = 'HR011'; END IF;
      NEW.score_pct := NEW.numeric_value;
    WHEN 'yes_no' THEN
      IF NEW.bool_value IS NULL OR NEW.option_id IS NOT NULL OR NEW.numeric_value IS NOT NULL THEN
        RAISE EXCEPTION '% espera sí o no', f.code USING ERRCODE = 'HR011'; END IF;
      NEW.score_pct := CASE WHEN NEW.bool_value THEN 100 ELSE 0 END;
    WHEN 'single_choice', 'multi_choice' THEN
      IF NEW.option_id IS NULL OR NEW.numeric_value IS NOT NULL OR NEW.bool_value IS NOT NULL THEN
        RAISE EXCEPTION '% espera una opción del catálogo', f.code USING ERRCODE = 'HR011'; END IF;
      SELECT count(*) INTO v_n FROM hr.performance_review_answers a
       WHERE a.tenant_id = NEW.tenant_id AND a.review_id = NEW.review_id AND a.factor_id = NEW.factor_id AND a.id <> NEW.id;
      IF f.response_type = 'single_choice' AND v_n > 0 THEN
        RAISE EXCEPTION '% admite una sola opción', f.code USING ERRCODE = 'HR011'; END IF;
      IF f.response_type = 'multi_choice' AND f.max_selections IS NOT NULL AND v_n + 1 > f.max_selections THEN
        RAISE EXCEPTION '% admite hasta % opciones', f.code, f.max_selections USING ERRCODE = 'HR011'; END IF;
      SELECT score_pct INTO NEW.score_pct FROM hr.eval_factor_options WHERE tenant_id = NEW.tenant_id AND id = NEW.option_id;
    WHEN 'text' THEN
      IF NEW.text_value IS NULL OR NEW.option_id IS NOT NULL OR NEW.numeric_value IS NOT NULL OR NEW.bool_value IS NOT NULL THEN
        RAISE EXCEPTION '% espera texto', f.code USING ERRCODE = 'HR011'; END IF;
      NEW.score_pct := NULL;
  END CASE;
  IF f.response_type NOT IN ('single_choice','multi_choice') AND EXISTS (
       SELECT 1 FROM hr.performance_review_answers a WHERE a.tenant_id = NEW.tenant_id AND a.review_id = NEW.review_id
          AND a.factor_id = NEW.factor_id AND a.id <> NEW.id) THEN
    RAISE EXCEPTION '% ya tiene respuesta', f.code USING ERRCODE = 'HR011';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_review_answer_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.performance_review_answers
  FOR EACH ROW EXECUTE FUNCTION hr.fn_review_answer_guard();

-- Puntaje por factor (multi_choice: suma de opciones con tope 100) y total ponderado sobre los factores respondidos
CREATE OR REPLACE FUNCTION hr.review_score(p_review uuid)
RETURNS numeric LANGUAGE sql STABLE AS $$
  WITH fs AS (
    SELECT f.id, f.weight_pct, LEAST(100, sum(a.score_pct)) AS s
      FROM hr.performance_review_answers a
      JOIN hr.eval_factors f ON f.tenant_id = a.tenant_id AND f.id = a.factor_id
     WHERE a.tenant_id = platform.current_tenant_id() AND a.review_id = p_review AND f.response_type <> 'text' AND f.weight_pct > 0
     GROUP BY f.id, f.weight_pct
  )
  SELECT CASE WHEN sum(weight_pct) > 0 THEN round(sum(weight_pct * s) / sum(weight_pct), 2) END FROM fs
$$;

CREATE OR REPLACE FUNCTION hr.fn_performance_review_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_missing text; t hr.eval_templates%ROWTYPE; c hr.performance_cycles%ROWTYPE; v_score numeric;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Una evaluación enviada no se borra' USING ERRCODE = 'HR003'; END IF;
    RETURN OLD;
  END IF;
  SELECT * INTO c FROM hr.performance_cycles WHERE tenant_id = NEW.tenant_id AND id = NEW.cycle_id;
  IF TG_OP = 'INSERT' THEN
    IF c.status <> 'open' THEN RAISE EXCEPTION 'El ciclo % no está abierto', c.code USING ERRCODE = 'HR003'; END IF;
    IF NEW.status <> 'draft' THEN RAISE EXCEPTION 'Una evaluación nace en borrador' USING ERRCODE = 'HR003'; END IF;
    IF NEW.evaluator_role = 'manager' AND NOT EXISTS (
         SELECT 1 FROM hr.employees e WHERE e.tenant_id = NEW.tenant_id AND e.id = NEW.employee_id
            AND (e.manager_employee_id IS NULL OR e.manager_employee_id = NEW.evaluator_employee_id)) THEN
      RAISE EXCEPTION 'El evaluador no es el jefe inmediato registrado' USING ERRCODE = 'HR006';
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.status IN ('acknowledged','cancelled') THEN
    RAISE EXCEPTION 'La evaluación está % y es inmutable', OLD.status USING ERRCODE = 'HR003';
  END IF;
  IF OLD.status = 'submitted' AND (NEW.status NOT IN ('submitted','acknowledged')
       OR (to_jsonb(NEW) - ARRAY['status','acknowledged_at','employee_comments','attachment_id','updated_at'])
          <> (to_jsonb(OLD) - ARRAY['status','acknowledged_at','employee_comments','attachment_id','updated_at'])) THEN
    RAISE EXCEPTION 'Una evaluación enviada solo admite el acuse y comentarios del colaborador' USING ERRCODE = 'HR003';
  END IF;
  IF NEW.status = 'submitted' AND OLD.status = 'draft' THEN
    SELECT string_agg(f.code, ', ' ORDER BY f.sort_order) INTO v_missing FROM hr.eval_factors f
     WHERE f.tenant_id = NEW.tenant_id AND f.template_id = c.template_id AND f.is_required
       AND NOT EXISTS (SELECT 1 FROM hr.performance_review_answers a WHERE a.tenant_id = f.tenant_id AND a.review_id = NEW.id AND a.factor_id = f.id);
    IF v_missing IS NOT NULL THEN
      RAISE EXCEPTION 'Faltan factores obligatorios: %', v_missing USING ERRCODE = 'HR012';
    END IF;
    SELECT * INTO t FROM hr.eval_templates WHERE tenant_id = NEW.tenant_id AND id = c.template_id;
    v_score := COALESCE(hr.review_score(NEW.id), 0);
    NEW.score_pct := v_score;
    NEW.total_score := round(t.scale_min + (t.scale_max - t.scale_min) * v_score / 100, 2);
    SELECT lvl->>'label' INTO NEW.rating_label FROM jsonb_array_elements(t.rating_levels) lvl
     WHERE (lvl->>'min')::numeric <= v_score ORDER BY (lvl->>'min')::numeric DESC LIMIT 1;
    NEW.submitted_at := COALESCE(NEW.submitted_at, now());
  END IF;
  IF NEW.status = 'acknowledged' THEN NEW.acknowledged_at := COALESCE(NEW.acknowledged_at, now()); END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_performance_review_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.performance_reviews
  FOR EACH ROW EXECUTE FUNCTION hr.fn_performance_review_guard();

-- ---------------------------------------------------------------------------
-- 8) Clima laboral: formatos, dimensiones, preguntas multi-respuesta, encuestas y respuestas
-- ---------------------------------------------------------------------------
CREATE TABLE hr.climate_templates (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code          text NOT NULL,
    version       integer NOT NULL DEFAULT 1 CHECK (version >= 1),
    name          text NOT NULL,
    description   text,
    status        text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','archived')),
    published_at  timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code, version)
);

CREATE TABLE hr.climate_dimensions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    template_id   uuid NOT NULL,
    code          text NOT NULL,                  -- liderazgo, comunicacion, ambiente, compensacion, crecimiento
    name          text NOT NULL,
    sort_order    integer NOT NULL DEFAULT 1,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, template_id, code),
    UNIQUE (tenant_id, template_id, id),
    FOREIGN KEY (tenant_id, template_id) REFERENCES hr.climate_templates (tenant_id, id) ON DELETE CASCADE
);

CREATE TABLE hr.climate_questions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    template_id       uuid NOT NULL,
    dimension_id      uuid,                       -- NULL = pregunta general (por ejemplo, NPS laboral)
    code              text NOT NULL,
    question_text     text NOT NULL,
    response_type     text NOT NULL CHECK (response_type IN ('likert_1_5','single_choice','multi_choice','nps_0_10','text')),
    allow_multiple    boolean NOT NULL DEFAULT false,
    max_selections    integer CHECK (max_selections IS NULL OR max_selections >= 1),
    is_required       boolean NOT NULL DEFAULT true,
    is_reverse_scored boolean NOT NULL DEFAULT false,   -- «Pienso en renunciar»: 5 = desfavorable
    sort_order        integer NOT NULL DEFAULT 1,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, template_id, code),
    UNIQUE (tenant_id, template_id, id),
    FOREIGN KEY (tenant_id, template_id) REFERENCES hr.climate_templates (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, template_id, dimension_id) REFERENCES hr.climate_dimensions (tenant_id, template_id, id),
    CHECK (allow_multiple = (response_type = 'multi_choice')),
    CHECK (max_selections IS NULL OR allow_multiple)
);

CREATE TABLE hr.climate_question_options (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    question_id   uuid NOT NULL,
    label         text NOT NULL,
    numeric_value numeric(6,2),                   -- peso o valor de la opción (likert/escala)
    sort_order    integer NOT NULL DEFAULT 1,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, question_id, id),
    UNIQUE (tenant_id, question_id, label),
    FOREIGN KEY (tenant_id, question_id) REFERENCES hr.climate_questions (tenant_id, id) ON DELETE CASCADE
);

CREATE OR REPLACE FUNCTION hr.fn_climate_template_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_bad text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Solo se borran formatos en borrador' USING ERRCODE = 'HR003'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'archived' THEN RAISE EXCEPTION 'Formato archivado: inmutable' USING ERRCODE = 'HR003'; END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'active' AND (NEW.status NOT IN ('active','archived')
       OR (to_jsonb(NEW) - ARRAY['status','updated_at']) <> (to_jsonb(OLD) - ARRAY['status','updated_at'])) THEN
    RAISE EXCEPTION 'Formato activo: cree una nueva versión para cambiarlo' USING ERRCODE = 'HR003';
  END IF;
  IF NEW.status = 'active' AND (TG_OP = 'INSERT' OR OLD.status = 'draft') THEN
    IF NOT EXISTS (SELECT 1 FROM hr.climate_questions WHERE tenant_id = NEW.tenant_id AND template_id = NEW.id) THEN
      RAISE EXCEPTION 'El formato no tiene preguntas' USING ERRCODE = 'HR010';
    END IF;
    SELECT string_agg(q.code, ', ') INTO v_bad FROM hr.climate_questions q
     WHERE q.tenant_id = NEW.tenant_id AND q.template_id = NEW.id AND q.response_type IN ('single_choice','multi_choice')
       AND (SELECT count(*) FROM hr.climate_question_options o WHERE o.tenant_id = q.tenant_id AND o.question_id = q.id) < 2;
    IF v_bad IS NOT NULL THEN
      RAISE EXCEPTION 'Preguntas de opción con menos de 2 opciones: %', v_bad USING ERRCODE = 'HR010';
    END IF;
    NEW.published_at := COALESCE(NEW.published_at, now());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_climate_template_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.climate_templates
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_template_guard();

CREATE OR REPLACE FUNCTION hr.fn_climate_structure_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_t uuid; v_tpl uuid; v_status text; v_q uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN v_t := OLD.tenant_id; ELSE v_t := NEW.tenant_id; END IF;
  IF TG_TABLE_NAME = 'climate_question_options' THEN
    IF TG_OP = 'DELETE' THEN v_q := OLD.question_id; ELSE v_q := NEW.question_id; END IF;
    SELECT template_id INTO v_tpl FROM hr.climate_questions WHERE tenant_id = v_t AND id = v_q;
  ELSIF TG_OP = 'DELETE' THEN v_tpl := OLD.template_id;
  ELSE v_tpl := NEW.template_id;
  END IF;
  SELECT status INTO v_status FROM hr.climate_templates WHERE tenant_id = v_t AND id = v_tpl;
  IF v_status IS NOT NULL AND v_status <> 'draft' THEN
    RAISE EXCEPTION 'El formato de clima está %: su estructura no cambia', v_status USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_climate_dimensions_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.climate_dimensions
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_structure_guard();
CREATE TRIGGER trg_climate_questions_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.climate_questions
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_structure_guard();
CREATE TRIGGER trg_climate_question_options_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.climate_question_options
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_structure_guard();

CREATE TABLE hr.climate_surveys (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code            text NOT NULL,
    name            text NOT NULL,                -- Clima 2026
    template_id     uuid NOT NULL,
    opens_at        date NOT NULL,
    closes_at       date NOT NULL,
    is_anonymous    boolean NOT NULL DEFAULT true,
    min_group_size  integer NOT NULL DEFAULT 3 CHECK (min_group_size >= 1),   -- umbral para mostrar resultados por grupo
    branch_id       uuid,                         -- NULL = todo el negocio
    status          text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','open','closed','cancelled')),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, template_id) REFERENCES hr.climate_templates (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id)   REFERENCES platform.branches (tenant_id, id),
    CHECK (closes_at >= opens_at),
    CHECK (NOT is_anonymous OR min_group_size >= 3)    -- con encuesta anónima nunca se muestran grupos de 1 o 2 personas
);

CREATE OR REPLACE FUNCTION hr.fn_climate_survey_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  IF NEW.status = 'open' AND (TG_OP = 'INSERT' OR OLD.status <> 'open') THEN
    SELECT status INTO v_status FROM hr.climate_templates WHERE tenant_id = NEW.tenant_id AND id = NEW.template_id;
    IF v_status <> 'active' THEN
      RAISE EXCEPTION 'Una encuesta solo se abre con un formato activo (está %)', v_status USING ERRCODE = 'HR013';
    END IF;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IN ('closed','cancelled') THEN
    RAISE EXCEPTION 'La encuesta % está cerrada', OLD.code USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status <> 'draft'
     AND (NEW.is_anonymous, NEW.min_group_size, NEW.template_id) IS DISTINCT FROM (OLD.is_anonymous, OLD.min_group_size, OLD.template_id) THEN
    RAISE EXCEPTION 'Anonimato, umbral y formato no cambian con la encuesta abierta' USING ERRCODE = 'HR013';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_climate_survey_guard BEFORE INSERT OR UPDATE ON hr.climate_surveys
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_survey_guard();

-- Huella del encuestado: la calcula el servidor API con un secreto que NO se guarda en la base,
-- así nadie con acceso a la base puede recalcularla para identificar a una persona.
CREATE OR REPLACE FUNCTION hr.climate_respondent_hash(p_survey uuid, p_employee uuid, p_server_secret text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT encode(sha256(convert_to(p_survey::text || ':' || p_employee::text || ':' || p_server_secret, 'UTF8')), 'hex')
$$;

CREATE TABLE hr.climate_responses (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    survey_id        uuid NOT NULL,
    department_id    uuid,                        -- segmento para resultados (sin identificar a la persona)
    branch_id        uuid,
    respondent_hash  text CHECK (respondent_hash IS NULL OR respondent_hash ~ '^[0-9a-f]{64}$'),
    employee_id      uuid,                        -- solo en encuestas no anónimas
    status           text NOT NULL DEFAULT 'in_progress' CHECK (status IN ('in_progress','submitted')),
    submitted_on     date,                        -- solo la fecha (sin hora) para no facilitar la identificación
    created_on       date NOT NULL DEFAULT CURRENT_DATE,   -- sin hora ni updated_at: protege el anonimato
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, survey_id)     REFERENCES hr.climate_surveys (tenant_id, id),
    FOREIGN KEY (tenant_id, department_id) REFERENCES hr.departments (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id)     REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)   REFERENCES hr.employees (tenant_id, id),
    CHECK (respondent_hash IS NOT NULL OR employee_id IS NOT NULL),
    CHECK (status <> 'submitted' OR submitted_on IS NOT NULL)
);
CREATE UNIQUE INDEX climate_responses_hash_uq ON hr.climate_responses (tenant_id, survey_id, respondent_hash) WHERE respondent_hash IS NOT NULL;
CREATE UNIQUE INDEX climate_responses_emp_uq ON hr.climate_responses (tenant_id, survey_id, employee_id) WHERE employee_id IS NOT NULL;
CREATE INDEX climate_responses_survey_idx ON hr.climate_responses (tenant_id, survey_id, department_id);

CREATE OR REPLACE FUNCTION hr.fn_climate_response_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE s hr.climate_surveys%ROWTYPE; v_missing text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status = 'submitted' THEN RAISE EXCEPTION 'Una respuesta enviada no se borra' USING ERRCODE = 'HR003'; END IF;
    RETURN OLD;
  END IF;
  SELECT * INTO s FROM hr.climate_surveys WHERE tenant_id = NEW.tenant_id AND id = NEW.survey_id;
  IF s.status <> 'open' THEN
    RAISE EXCEPTION 'La encuesta % no está abierta', s.code USING ERRCODE = 'HR013';
  END IF;
  IF s.is_anonymous AND (NEW.employee_id IS NOT NULL OR NEW.respondent_hash IS NULL) THEN
    RAISE EXCEPTION 'Encuesta anónima: se registra solo la huella, nunca el colaborador' USING ERRCODE = 'HR013';
  END IF;
  IF NOT s.is_anonymous AND NEW.employee_id IS NULL THEN
    RAISE EXCEPTION 'Encuesta nominal: indique el colaborador' USING ERRCODE = 'HR013';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'submitted' THEN RAISE EXCEPTION 'Una respuesta enviada es inmutable' USING ERRCODE = 'HR003'; END IF;
    IF (NEW.survey_id, NEW.respondent_hash, NEW.employee_id) IS DISTINCT FROM (OLD.survey_id, OLD.respondent_hash, OLD.employee_id) THEN
      RAISE EXCEPTION 'La encuesta y el encuestado no cambian' USING ERRCODE = 'HR003';
    END IF;
  END IF;
  IF NEW.status = 'submitted' AND (TG_OP = 'INSERT' OR OLD.status <> 'submitted') THEN
    SELECT string_agg(q.code, ', ' ORDER BY q.sort_order) INTO v_missing FROM hr.climate_questions q
     WHERE q.tenant_id = NEW.tenant_id AND q.template_id = s.template_id AND q.is_required
       AND NOT EXISTS (SELECT 1 FROM hr.climate_response_answers a WHERE a.tenant_id = q.tenant_id AND a.response_id = NEW.id AND a.question_id = q.id);
    IF v_missing IS NOT NULL THEN
      RAISE EXCEPTION 'Faltan preguntas obligatorias: %', v_missing USING ERRCODE = 'HR012';
    END IF;
    NEW.submitted_on := COALESCE(NEW.submitted_on, CURRENT_DATE);
  END IF;
  RETURN NEW;
END $$;

CREATE TABLE hr.climate_response_answers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    response_id    uuid NOT NULL,
    question_id    uuid NOT NULL,
    option_id      uuid,                          -- una fila por opción elegida (multi-respuesta)
    numeric_value  numeric(6,2),                  -- likert 1–5, NPS 0–10 o valor de la opción
    text_value     text,
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, response_id) REFERENCES hr.climate_responses (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, question_id) REFERENCES hr.climate_questions (tenant_id, id),
    FOREIGN KEY (tenant_id, question_id, option_id) REFERENCES hr.climate_question_options (tenant_id, question_id, id),
    CHECK (num_nonnulls(option_id, numeric_value, text_value) >= 1)
);
CREATE UNIQUE INDEX climate_response_answers_uq ON hr.climate_response_answers (tenant_id, response_id, question_id, option_id) NULLS NOT DISTINCT;
CREATE INDEX climate_response_answers_q_idx ON hr.climate_response_answers (tenant_id, question_id);

CREATE TRIGGER trg_climate_response_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.climate_responses
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_response_guard();

CREATE OR REPLACE FUNCTION hr.fn_climate_answer_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE rs hr.climate_responses%ROWTYPE; q hr.climate_questions%ROWTYPE; v_tpl uuid; v_n integer; v_t uuid; v_resp uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN v_t := OLD.tenant_id; v_resp := OLD.response_id; ELSE v_t := NEW.tenant_id; v_resp := NEW.response_id; END IF;
  SELECT * INTO rs FROM hr.climate_responses WHERE tenant_id = v_t AND id = v_resp;
  IF rs.status = 'submitted' THEN
    RAISE EXCEPTION 'La respuesta ya se envió: es inmutable' USING ERRCODE = 'HR003';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  SELECT template_id INTO v_tpl FROM hr.climate_surveys WHERE tenant_id = rs.tenant_id AND id = rs.survey_id;
  SELECT * INTO q FROM hr.climate_questions WHERE tenant_id = NEW.tenant_id AND id = NEW.question_id;
  IF q.template_id <> v_tpl THEN
    RAISE EXCEPTION 'La pregunta % no pertenece a la encuesta', q.code USING ERRCODE = 'HR011';
  END IF;
  SELECT count(*) INTO v_n FROM hr.climate_response_answers a
   WHERE a.tenant_id = NEW.tenant_id AND a.response_id = NEW.response_id AND a.question_id = NEW.question_id AND a.id <> NEW.id;
  CASE q.response_type
    WHEN 'likert_1_5' THEN
      IF NEW.option_id IS NOT NULL THEN
        SELECT numeric_value INTO NEW.numeric_value FROM hr.climate_question_options WHERE tenant_id = NEW.tenant_id AND id = NEW.option_id;
      END IF;
      IF NEW.numeric_value IS NULL OR NEW.numeric_value NOT IN (1,2,3,4,5) THEN
        RAISE EXCEPTION '% espera un valor entero de 1 a 5', q.code USING ERRCODE = 'HR011'; END IF;
    WHEN 'nps_0_10' THEN
      IF NEW.numeric_value IS NULL OR NEW.numeric_value <> trunc(NEW.numeric_value) OR NEW.numeric_value NOT BETWEEN 0 AND 10 OR NEW.option_id IS NOT NULL THEN
        RAISE EXCEPTION '% espera un valor entero de 0 a 10', q.code USING ERRCODE = 'HR011'; END IF;
    WHEN 'single_choice', 'multi_choice' THEN
      IF NEW.option_id IS NULL THEN RAISE EXCEPTION '% espera una opción del catálogo', q.code USING ERRCODE = 'HR011'; END IF;
      SELECT numeric_value INTO NEW.numeric_value FROM hr.climate_question_options WHERE tenant_id = NEW.tenant_id AND id = NEW.option_id;
      IF q.response_type = 'multi_choice' AND q.max_selections IS NOT NULL AND v_n + 1 > q.max_selections THEN
        RAISE EXCEPTION '% admite hasta % opciones', q.code, q.max_selections USING ERRCODE = 'HR011'; END IF;
    WHEN 'text' THEN
      IF NEW.text_value IS NULL OR NEW.option_id IS NOT NULL OR NEW.numeric_value IS NOT NULL THEN
        RAISE EXCEPTION '% espera texto', q.code USING ERRCODE = 'HR011'; END IF;
  END CASE;
  IF q.response_type <> 'multi_choice' AND v_n > 0 THEN
    RAISE EXCEPTION '% admite una sola respuesta por encuestado', q.code USING ERRCODE = 'HR014';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_climate_answer_guard BEFORE INSERT OR UPDATE OR DELETE ON hr.climate_response_answers
  FOR EACH ROW EXECUTE FUNCTION hr.fn_climate_answer_guard();
