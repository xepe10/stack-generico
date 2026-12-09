-- =============================================================================
-- FIN (v2.1) – CAJA CHICA FORMAL: fondo fijo (imprest), vales, arqueos y reposiciones
-- Modelo de fondo fijo: efectivo en caja + vales pendientes = monto del fondo.
-- Se repone con el total de los vales aprobados; al pagarse la reposición los
-- vales pasan a 'liquidated'. Códigos de error propios:
--   PC001 vale mayor al máximo por vale            PC002 vales pendientes exceden el fondo
--   PC003 vale/arqueo/reposición inmutable         PC004 reposición inconsistente
--   PC005 la cuenta de dinero no es de caja chica  PC006 segregación de funciones / arqueo
-- =============================================================================

-- Configuración 1:1 con la cuenta de dinero (petty_cash, change_fund o cash_expenses)
CREATE TABLE fin.petty_cash_funds (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    money_account_id          uuid NOT NULL,
    name                      text NOT NULL,
    imprest_limit             core.money NOT NULL CHECK (imprest_limit > 0),          -- monto asignado del fondo fijo
    replenishment_threshold   core.money NOT NULL DEFAULT 0 CHECK (replenishment_threshold >= 0),  -- se pide reposición cuando el efectivo teórico baja de aquí
    max_single_voucher        core.money CHECK (max_single_voucher IS NULL OR max_single_voucher > 0),
    replenish_from_account_id uuid,                      -- banco/caja de donde sale la reposición
    expense_default_account_id uuid,                     -- categoría por defecto de los vales
    count_every_days          integer NOT NULL DEFAULT 30 CHECK (count_every_days > 0),   -- frecuencia esperada de arqueos
    last_voucher_no           integer NOT NULL DEFAULT 0,
    last_replenishment_no     integer NOT NULL DEFAULT 0,
    is_active                 boolean NOT NULL DEFAULT true,
    notes                     text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, money_account_id) REFERENCES fin.money_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, replenish_from_account_id) REFERENCES fin.money_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, expense_default_account_id) REFERENCES fin.accounts (tenant_id, id),
    UNIQUE (tenant_id, money_account_id),
    CHECK (replenishment_threshold < imprest_limit),
    CHECK (max_single_voucher IS NULL OR max_single_voucher <= imprest_limit),
    CHECK (replenish_from_account_id IS NULL OR replenish_from_account_id <> money_account_id)
);

CREATE OR REPLACE FUNCTION fin.fn_petty_cash_fund_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_kind text;
BEGIN
  SELECT kind INTO v_kind FROM fin.money_accounts WHERE tenant_id = NEW.tenant_id AND id = NEW.money_account_id;
  IF v_kind NOT IN ('petty_cash','change_fund','cash_expenses') THEN
    RAISE EXCEPTION 'La cuenta de dinero % es de tipo %: un fondo de caja chica requiere petty_cash, change_fund o cash_expenses',
      NEW.money_account_id, v_kind USING ERRCODE = 'PC005';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_petty_cash_fund_guard BEFORE INSERT OR UPDATE OF money_account_id ON fin.petty_cash_funds
  FOR EACH ROW EXECUTE FUNCTION fin.fn_petty_cash_fund_guard();

-- Reposiciones de fondo fijo
CREATE TABLE fin.petty_cash_replenishments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fund_id                uuid NOT NULL,
    replenishment_number   integer,                      -- correlativo por fondo (lo asigna el trigger)
    replenishment_date     date NOT NULL DEFAULT CURRENT_DATE,
    period_from            date,
    period_to              date,
    vouchers_total         core.money NOT NULL DEFAULT 0,  -- suma de vales ligados (se fija al aprobar)
    amount_replenished     core.money NOT NULL CHECK (amount_replenished > 0),
    source_money_account_id uuid,                        -- banco/caja de origen del reembolso
    status                 text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','paid','void')),
    approval_request_id    uuid,
    bank_movement_id       uuid,
    fin_transaction_id     uuid,                         -- ingreso a la caja chica
    journal_entry_id       uuid,
    approved_at            timestamptz,
    paid_at                timestamptz,
    notes                  text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fund_id) REFERENCES fin.petty_cash_funds (tenant_id, id),
    FOREIGN KEY (tenant_id, source_money_account_id) REFERENCES fin.money_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    UNIQUE (tenant_id, fund_id, replenishment_number),
    CHECK (period_to IS NULL OR period_from IS NULL OR period_to >= period_from),
    CHECK (status = 'draft' OR status = 'void' OR approval_request_id IS NOT NULL),   -- mover dinero exige aprobación humana
    CHECK (status NOT IN ('approved','paid') OR approved_at IS NOT NULL),
    CHECK (status <> 'paid' OR (paid_at IS NOT NULL AND source_money_account_id IS NOT NULL))
);
CREATE INDEX pc_repl_fund_idx ON fin.petty_cash_replenishments (tenant_id, fund_id, replenishment_date DESC);
CREATE UNIQUE INDEX pc_repl_bank_mov_uq ON fin.petty_cash_replenishments (tenant_id, bank_movement_id)
  WHERE bank_movement_id IS NOT NULL AND status <> 'void';
CREATE UNIQUE INDEX pc_repl_one_open_uq ON fin.petty_cash_replenishments (tenant_id, fund_id)
  WHERE status IN ('draft','approved');                 -- una sola reposición abierta por fondo

-- Vales / comprobantes de caja chica
CREATE TABLE fin.petty_cash_vouchers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fund_id             uuid NOT NULL,
    voucher_number      integer,                         -- correlativo por fondo (lo asigna el trigger)
    voucher_date        date NOT NULL DEFAULT CURRENT_DATE,
    amount              core.money NOT NULL CHECK (amount > 0),
    account_id          uuid NOT NULL,                   -- categoría / cuenta del gasto
    supplier_id         uuid,
    beneficiary_name    text,
    employee_id         uuid,                            -- quien recibe o solicita el efectivo
    business_unit_id    uuid,
    description         text NOT NULL,
    receipt_type        text NOT NULL DEFAULT 'sin_comprobante' CHECK (receipt_type IN ('fel','recibo_simple','sin_comprobante')),
    fel_document_id     uuid,                            -- factura FEL (DTE recibido) si la hay
    is_deductible       boolean NOT NULL DEFAULT false,  -- solo es deducible con FEL
    attachment_id       uuid,                            -- foto del ticket / recibo (core.attachments)
    status              text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','liquidated','void')),
    approved_by         text,
    approved_at         timestamptz,
    void_reason         text,
    fin_transaction_id  uuid,                            -- salida registrada en el libro de caja
    replenishment_id    uuid,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fund_id) REFERENCES fin.petty_cash_funds (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, replenishment_id) REFERENCES fin.petty_cash_replenishments (tenant_id, id),
    UNIQUE (tenant_id, fund_id, voucher_number),
    CHECK ((receipt_type = 'fel') = (fel_document_id IS NOT NULL)),
    CHECK (NOT is_deductible OR receipt_type = 'fel'),
    CHECK (status NOT IN ('approved','liquidated') OR attachment_id IS NOT NULL OR fel_document_id IS NOT NULL OR receipt_type = 'sin_comprobante'),
    CHECK (status NOT IN ('approved','liquidated') OR approved_at IS NOT NULL),
    CHECK (status <> 'liquidated' OR replenishment_id IS NOT NULL),
    CHECK (status <> 'void' OR void_reason IS NOT NULL),
    CHECK (receipt_type <> 'sin_comprobante' OR beneficiary_name IS NOT NULL OR supplier_id IS NOT NULL OR employee_id IS NOT NULL)
);
CREATE INDEX pc_vouchers_fund_idx ON fin.petty_cash_vouchers (tenant_id, fund_id, status, voucher_date);
CREATE INDEX pc_vouchers_repl_idx ON fin.petty_cash_vouchers (tenant_id, replenishment_id) WHERE replenishment_id IS NOT NULL;
CREATE UNIQUE INDEX pc_vouchers_fel_uq ON fin.petty_cash_vouchers (tenant_id, fel_document_id)
  WHERE fel_document_id IS NOT NULL AND status <> 'void';       -- una factura no se paga dos veces con caja chica

-- Arqueos físicos
CREATE TABLE fin.petty_cash_counts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fund_id                uuid NOT NULL,
    counted_at             timestamptz NOT NULL DEFAULT now(),
    custodian_employee_id  uuid NOT NULL,
    auditor_employee_id    uuid,                          -- quien verifica (distinto del custodio)
    denominations          jsonb,                         -- {"200":2,"100":5,"0.25":4} = cantidad por denominación
    counted_cash           core.money NOT NULL CHECK (counted_cash >= 0),
    unliquidated_vouchers  core.money NOT NULL DEFAULT 0, -- vales draft + approved a la hora del arqueo
    expected_balance       core.money NOT NULL,           -- fondo - vales pendientes
    difference             core.money GENERATED ALWAYS AS (counted_cash - expected_balance) STORED,   -- + sobrante / - faltante
    status                 text NOT NULL DEFAULT 'open' CHECK (status IN ('open','approved','adjusted')),
    approved_at            timestamptz,
    journal_entry_id       uuid,                          -- póliza de ajuste por faltante o sobrante
    notes                  text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fund_id) REFERENCES fin.petty_cash_funds (tenant_id, id),
    FOREIGN KEY (tenant_id, custodian_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, auditor_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    CHECK (auditor_employee_id IS NULL OR auditor_employee_id <> custodian_employee_id),
    CHECK (status = 'open' OR (auditor_employee_id IS NOT NULL AND approved_at IS NOT NULL)),
    CHECK (status <> 'adjusted' OR (journal_entry_id IS NOT NULL AND difference <> 0))
);
CREATE INDEX pc_counts_fund_idx ON fin.petty_cash_counts (tenant_id, fund_id, counted_at DESC);

-- ---------------------------------------------------------------------------
-- Cálculos auxiliares
-- ---------------------------------------------------------------------------
-- Vales pendientes de liquidar (el efectivo ya salió): borrador + aprobados
CREATE OR REPLACE FUNCTION fin.petty_cash_pending(p_fund_id uuid, p_exclude uuid DEFAULT NULL)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT COALESCE(sum(amount), 0) FROM fin.petty_cash_vouchers
   WHERE tenant_id = platform.current_tenant_id() AND fund_id = p_fund_id
     AND status IN ('draft','approved') AND (p_exclude IS NULL OR id <> p_exclude)
$$;

CREATE OR REPLACE FUNCTION fin.fn_petty_cash_voucher_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE f fin.petty_cash_funds%ROWTYPE; v_pending numeric; v_status text; v_fund uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN
      RAISE EXCEPTION 'El vale % está %: no se borra, se anula', OLD.voucher_number, OLD.status USING ERRCODE = 'PC003';
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'liquidated' THEN
      RAISE EXCEPTION 'El vale % ya está liquidado (reposición pagada): es inmutable', OLD.voucher_number USING ERRCODE = 'PC003';
    END IF;
    IF OLD.status = 'void' THEN
      RAISE EXCEPTION 'El vale % está anulado', OLD.voucher_number USING ERRCODE = 'PC003';
    END IF;
    IF OLD.status = 'approved' AND NEW.status = 'approved'
       AND (NEW.amount, NEW.account_id, NEW.fund_id, NEW.voucher_date) IS DISTINCT FROM (OLD.amount, OLD.account_id, OLD.fund_id, OLD.voucher_date) THEN
      RAISE EXCEPTION 'El vale % está aprobado: no se cambia monto, fecha, fondo ni cuenta', OLD.voucher_number USING ERRCODE = 'PC003';
    END IF;
    IF NEW.fund_id <> OLD.fund_id THEN
      RAISE EXCEPTION 'Un vale no cambia de fondo' USING ERRCODE = 'PC003';
    END IF;
  END IF;

  SELECT * INTO f FROM fin.petty_cash_funds WHERE tenant_id = NEW.tenant_id AND id = NEW.fund_id FOR UPDATE;

  IF NEW.status IN ('draft','approved') THEN
    IF f.max_single_voucher IS NOT NULL AND NEW.amount > f.max_single_voucher THEN
      RAISE EXCEPTION 'Vale de Q% excede el máximo por vale de Q% del fondo "%"', NEW.amount, f.max_single_voucher, f.name USING ERRCODE = 'PC001';
    END IF;
    SELECT COALESCE(sum(amount), 0) INTO v_pending FROM fin.petty_cash_vouchers
     WHERE tenant_id = NEW.tenant_id AND fund_id = NEW.fund_id AND status IN ('draft','approved') AND id <> NEW.id;
    IF v_pending + NEW.amount > f.imprest_limit THEN
      RAISE EXCEPTION 'Vales pendientes (Q% + Q%) exceden el fondo de Q%: reponga el fondo primero', v_pending, NEW.amount, f.imprest_limit USING ERRCODE = 'PC002';
    END IF;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.voucher_number IS NULL THEN
      UPDATE fin.petty_cash_funds SET last_voucher_no = last_voucher_no + 1
       WHERE tenant_id = NEW.tenant_id AND id = NEW.fund_id RETURNING last_voucher_no INTO NEW.voucher_number;
    END IF;
    IF NEW.status NOT IN ('draft') THEN
      RAISE EXCEPTION 'Los vales se crean en borrador' USING ERRCODE = 'PC003';
    END IF;
  END IF;

  IF NEW.status = 'approved' AND (TG_OP = 'INSERT' OR OLD.status <> 'approved') THEN
    NEW.approved_at := COALESCE(NEW.approved_at, now());
    NEW.approved_by := COALESCE(NEW.approved_by, NULLIF(current_setting('app.actor_id', true), ''), current_user::text);
  END IF;

  -- Ligar a una reposición: solo vales aprobados del mismo fondo y reposición abierta
  IF NEW.replenishment_id IS NOT NULL AND (TG_OP = 'INSERT' OR NEW.replenishment_id IS DISTINCT FROM OLD.replenishment_id) THEN
    SELECT r.status, r.fund_id INTO v_status, v_fund FROM fin.petty_cash_replenishments r
     WHERE r.tenant_id = NEW.tenant_id AND r.id = NEW.replenishment_id;
    IF v_fund <> NEW.fund_id OR v_status NOT IN ('draft') OR NEW.status <> 'approved' THEN
      RAISE EXCEPTION 'Solo se ligan vales aprobados a una reposición en borrador del mismo fondo' USING ERRCODE = 'PC004';
    END IF;
  END IF;
  IF NEW.status = 'void' AND NEW.replenishment_id IS NOT NULL THEN
    RAISE EXCEPTION 'Un vale ligado a una reposición no se anula: quítelo de la reposición primero' USING ERRCODE = 'PC004';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_petty_cash_voucher_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.petty_cash_vouchers
  FOR EACH ROW EXECUTE FUNCTION fin.fn_petty_cash_voucher_guard();

-- Arqueo: calcula total por denominación, vales pendientes y saldo esperado
CREATE OR REPLACE FUNCTION fin.fn_petty_cash_count_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE f fin.petty_cash_funds%ROWTYPE; v_den numeric;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Los arqueos no se borran' USING ERRCODE = 'PC003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status <> 'open' THEN
    IF NOT (OLD.status = 'approved' AND NEW.status = 'adjusted'
            AND (to_jsonb(NEW) - ARRAY['status','journal_entry_id','updated_at','difference'])
              = (to_jsonb(OLD) - ARRAY['status','journal_entry_id','updated_at','difference'])) THEN
      RAISE EXCEPTION 'Arqueo % ya aprobado: solo puede pasar a ajustado con su póliza', OLD.id USING ERRCODE = 'PC003';
    END IF;
    RETURN NEW;
  END IF;

  SELECT * INTO f FROM fin.petty_cash_funds WHERE tenant_id = NEW.tenant_id AND id = NEW.fund_id;
  IF NEW.denominations IS NOT NULL AND NEW.denominations <> '{}'::jsonb THEN
    SELECT sum(k.key::numeric * k.value::numeric) INTO v_den FROM jsonb_each_text(NEW.denominations) k;
    IF NEW.counted_cash IS NULL THEN
      NEW.counted_cash := v_den;
    ELSIF abs(NEW.counted_cash - v_den) > 0.005 THEN
      RAISE EXCEPTION 'El total contado Q% no coincide con las denominaciones (Q%)', NEW.counted_cash, v_den USING ERRCODE = 'PC006';
    END IF;
  END IF;
  IF NEW.counted_cash IS NULL THEN
    RAISE EXCEPTION 'Indique el efectivo contado o las denominaciones' USING ERRCODE = 'PC006';
  END IF;
  IF TG_OP = 'INSERT' THEN
    SELECT COALESCE(sum(amount), 0) INTO NEW.unliquidated_vouchers FROM fin.petty_cash_vouchers
     WHERE tenant_id = NEW.tenant_id AND fund_id = NEW.fund_id AND status IN ('draft','approved')
       AND created_at <= NEW.counted_at;
    NEW.expected_balance := f.imprest_limit - NEW.unliquidated_vouchers;
  END IF;
  IF NEW.status = 'approved' AND (TG_OP = 'INSERT' OR OLD.status = 'open') THEN
    NEW.approved_at := COALESCE(NEW.approved_at, now());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_petty_cash_count_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.petty_cash_counts
  FOR EACH ROW EXECUTE FUNCTION fin.fn_petty_cash_count_guard();

-- Reposición: asigna número, suma vales al aprobar, exige cuadre al pagar y liquida vales
CREATE OR REPLACE FUNCTION fin.fn_petty_cash_replenishment_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_sum numeric; v_n integer; v_appr text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN
      RAISE EXCEPTION 'La reposición % está %: no se borra', OLD.replenishment_number, OLD.status USING ERRCODE = 'PC003';
    END IF;
    UPDATE fin.petty_cash_vouchers SET replenishment_id = NULL WHERE tenant_id = OLD.tenant_id AND replenishment_id = OLD.id;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IN ('paid','void') THEN
    RAISE EXCEPTION 'La reposición % está % y es inmutable', OLD.replenishment_number, OLD.status USING ERRCODE = 'PC003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'approved' AND NEW.status = 'approved'
     AND NEW.amount_replenished <> OLD.amount_replenished THEN
    RAISE EXCEPTION 'Reposición aprobada: no se cambia el monto' USING ERRCODE = 'PC003';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.replenishment_number IS NULL THEN
      UPDATE fin.petty_cash_funds SET last_replenishment_no = last_replenishment_no + 1
       WHERE tenant_id = NEW.tenant_id AND id = NEW.fund_id RETURNING last_replenishment_no INTO NEW.replenishment_number;
    END IF;
    IF NEW.status <> 'draft' THEN
      RAISE EXCEPTION 'Las reposiciones se crean en borrador' USING ERRCODE = 'PC003';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.status IN ('approved','paid') AND OLD.status = 'draft' THEN
    SELECT a.status INTO v_appr FROM platform.approval_requests a WHERE a.tenant_id = NEW.tenant_id AND a.id = NEW.approval_request_id;
    IF v_appr IS NULL OR v_appr NOT IN ('approved','executed') THEN
      RAISE EXCEPTION 'La reposición requiere una aprobación humana aprobada (estado actual: %)', COALESCE(v_appr,'ninguna') USING ERRCODE = 'PC004';
    END IF;
    SELECT COALESCE(sum(amount), 0), count(*), min(voucher_date), max(voucher_date) INTO v_sum, v_n, NEW.period_from, NEW.period_to
      FROM fin.petty_cash_vouchers WHERE tenant_id = NEW.tenant_id AND replenishment_id = NEW.id AND status = 'approved';
    IF v_n = 0 THEN
      RAISE EXCEPTION 'La reposición no tiene vales aprobados' USING ERRCODE = 'PC004';
    END IF;
    NEW.vouchers_total := v_sum;
    NEW.approved_at := COALESCE(NEW.approved_at, now());
  END IF;
  IF NEW.status = 'paid' THEN
    IF NEW.amount_replenished <> NEW.vouchers_total THEN
      RAISE EXCEPTION 'Monto repuesto Q% distinto del total de vales Q%: el fondo fijo se repone exactamente', NEW.amount_replenished, NEW.vouchers_total USING ERRCODE = 'PC004';
    END IF;
    NEW.paid_at := COALESCE(NEW.paid_at, now());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_petty_cash_replenishment_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.petty_cash_replenishments
  FOR EACH ROW EXECUTE FUNCTION fin.fn_petty_cash_replenishment_guard();

CREATE OR REPLACE FUNCTION fin.fn_petty_cash_replenishment_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'paid' AND OLD.status <> 'paid' THEN
    UPDATE fin.petty_cash_vouchers SET status = 'liquidated'
     WHERE tenant_id = NEW.tenant_id AND replenishment_id = NEW.id AND status = 'approved';
  ELSIF NEW.status = 'void' AND OLD.status <> 'void' THEN
    UPDATE fin.petty_cash_vouchers SET replenishment_id = NULL
     WHERE tenant_id = NEW.tenant_id AND replenishment_id = NEW.id AND status = 'approved';
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_petty_cash_replenishment_after AFTER UPDATE OF status ON fin.petty_cash_replenishments
  FOR EACH ROW EXECUTE FUNCTION fin.fn_petty_cash_replenishment_after();

-- ---------------------------------------------------------------------------
-- Funciones de operación
-- ---------------------------------------------------------------------------
-- Registra la salida de efectivo del vale en el libro de caja (idempotente)
CREATE OR REPLACE FUNCTION fin.post_petty_cash_voucher(p_voucher_id uuid)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v fin.petty_cash_vouchers%ROWTYPE; f fin.petty_cash_funds%ROWTYPE; v_txn uuid;
BEGIN
  SELECT * INTO v FROM fin.petty_cash_vouchers WHERE tenant_id = platform.current_tenant_id() AND id = p_voucher_id;
  IF NOT FOUND OR v.status NOT IN ('approved') THEN
    RAISE EXCEPTION 'Solo se registran vales aprobados' USING ERRCODE = 'PC003';
  END IF;
  IF v.fin_transaction_id IS NOT NULL THEN RETURN v.fin_transaction_id; END IF;
  SELECT * INTO f FROM fin.petty_cash_funds WHERE tenant_id = v.tenant_id AND id = v.fund_id;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, business_date, amount, amount_gtq, account_id, business_unit_id,
         supplier_id, employee_id, description, counterparty, reference, fel_document_id, status)
  VALUES (v.tenant_id, f.money_account_id, v.voucher_date, v.voucher_date, -v.amount, -v.amount, v.account_id, v.business_unit_id,
          v.supplier_id, v.employee_id, v.description, COALESCE(v.beneficiary_name, 'Caja chica'), 'VCC-' || v.voucher_number,
          v.fel_document_id, 'cleared')
  RETURNING id INTO v_txn;
  UPDATE fin.petty_cash_vouchers SET fin_transaction_id = v_txn WHERE tenant_id = v.tenant_id AND id = v.id;
  RETURN v_txn;
END $$;

-- Crea una reposición en borrador con todos los vales aprobados sin reposición
CREATE OR REPLACE FUNCTION fin.build_petty_cash_replenishment(p_fund_id uuid, p_date date DEFAULT CURRENT_DATE)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v_t uuid := platform.current_tenant_id(); f fin.petty_cash_funds%ROWTYPE; v_id uuid; v_sum numeric; v_from date; v_to date;
BEGIN
  SELECT * INTO f FROM fin.petty_cash_funds WHERE tenant_id = v_t AND id = p_fund_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Fondo inexistente' USING ERRCODE = 'PC004'; END IF;
  SELECT COALESCE(sum(amount),0), min(voucher_date), max(voucher_date) INTO v_sum, v_from, v_to
    FROM fin.petty_cash_vouchers WHERE tenant_id = v_t AND fund_id = p_fund_id AND status = 'approved' AND replenishment_id IS NULL;
  IF v_sum = 0 THEN RAISE EXCEPTION 'No hay vales aprobados pendientes de reponer' USING ERRCODE = 'PC004'; END IF;
  INSERT INTO fin.petty_cash_replenishments (tenant_id, fund_id, replenishment_date, period_from, period_to, vouchers_total,
         amount_replenished, source_money_account_id)
  VALUES (v_t, p_fund_id, p_date, v_from, v_to, v_sum, v_sum, f.replenish_from_account_id) RETURNING id INTO v_id;
  UPDATE fin.petty_cash_vouchers SET replenishment_id = v_id
   WHERE tenant_id = v_t AND fund_id = p_fund_id AND status = 'approved' AND replenishment_id IS NULL;
  RETURN v_id;
END $$;

-- Paga una reposición aprobada: traslado de la cuenta origen a la caja chica (par de transacciones) y liquida los vales
CREATE OR REPLACE FUNCTION fin.pay_petty_cash_replenishment(p_replenishment_id uuid, p_bank_movement_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE r fin.petty_cash_replenishments%ROWTYPE; f fin.petty_cash_funds%ROWTYPE; v_grp uuid := gen_random_uuid(); v_in uuid;
BEGIN
  SELECT * INTO r FROM fin.petty_cash_replenishments WHERE tenant_id = platform.current_tenant_id() AND id = p_replenishment_id;
  IF NOT FOUND OR r.status <> 'approved' THEN
    RAISE EXCEPTION 'Solo se pagan reposiciones aprobadas' USING ERRCODE = 'PC004';
  END IF;
  IF r.source_money_account_id IS NULL THEN
    RAISE EXCEPTION 'La reposición no tiene cuenta de origen' USING ERRCODE = 'PC004';
  END IF;
  SELECT * INTO f FROM fin.petty_cash_funds WHERE tenant_id = r.tenant_id AND id = r.fund_id;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, amount, amount_gtq, description, reference, transfer_group_id, bank_movement_id, approval_request_id, status)
  VALUES (r.tenant_id, r.source_money_account_id, r.replenishment_date, -r.amount_replenished, -r.amount_replenished,
          'Reposición caja chica #' || r.replenishment_number, 'REP-' || r.replenishment_number, v_grp, p_bank_movement_id, r.approval_request_id, 'cleared');
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, amount, amount_gtq, description, reference, transfer_group_id, approval_request_id, status)
  VALUES (r.tenant_id, f.money_account_id, r.replenishment_date, r.amount_replenished, r.amount_replenished,
          'Reposición caja chica #' || r.replenishment_number, 'REP-' || r.replenishment_number, v_grp, r.approval_request_id, 'cleared')
  RETURNING id INTO v_in;
  UPDATE fin.petty_cash_replenishments
     SET status = 'paid', bank_movement_id = COALESCE(p_bank_movement_id, bank_movement_id), fin_transaction_id = v_in
   WHERE tenant_id = r.tenant_id AND id = r.id;
  RETURN v_in;
END $$;
