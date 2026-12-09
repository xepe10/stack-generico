-- =============================================================================
-- FIN (v2.2) – SOCIEDAD Y SOCIOS: aportaciones de capital, cesiones, cuenta
-- corriente / préstamos de socios y distribución de utilidades (reserva legal,
-- retención ISR sobre dividendos). Extiende fin.partners y fin.profit_distributions
-- sin romper sus llaves ni sus consultas.
-- Códigos de error propios:
--   PS001 las participaciones vigentes no suman 100 %   PS002 falta aprobación humana aprobada
--   PS003 registro inmutable o flujo de estados inválido PS004 distribución inconsistente (utilidad, reserva, montos)
--   PS005 préstamo: saldo o tipo de movimiento inválido  PS006 cesión / participación inconsistente
-- Las tasas (reserva legal 5 %, ISR dividendos 5 %) viven en acct.statutory_rates
-- (rate_code 'reserva_legal' e 'isr_dividendos'); validar con el contador.
-- =============================================================================

-- Verifica que una solicitud de aprobación humana esté aprobada
CREATE OR REPLACE FUNCTION fin.assert_human_approval(p_tenant uuid, p_approval uuid, p_what text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  SELECT a.status INTO v_status FROM platform.approval_requests a WHERE a.tenant_id = p_tenant AND a.id = p_approval;
  IF v_status IS NULL OR v_status NOT IN ('approved','executed') THEN
    RAISE EXCEPTION '% requiere una aprobación humana aprobada (estado actual: %)', p_what, COALESCE(v_status, 'ninguna')
      USING ERRCODE = 'PS002';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 1) Movimientos de capital y de participación
-- ---------------------------------------------------------------------------
CREATE TABLE fin.partner_capital_movements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    partner_id              uuid NOT NULL,                 -- socio que aporta, retira o cede
    counterparty_partner_id uuid,                          -- cesionario (solo en cesiones)
    movement_type           text NOT NULL CHECK (movement_type IN ('aportacion_efectivo','aportacion_especie','reinversion_utilidades',
                                                                   'retiro_capital','cesion_participacion','ajuste_participacion')),
    movement_date           date NOT NULL DEFAULT CURRENT_DATE,
    amount                  core.money NOT NULL DEFAULT 0 CHECK (amount >= 0),
    currency                core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate                 numeric(12,6) CHECK (fx_rate IS NULL OR fx_rate > 0),
    amount_gtq              core.money NOT NULL,           -- si se omite: amount × fx_rate (lo calcula el trigger)
    shares_delta            numeric(18,4),                 -- acciones o cuotas que se suman (aporte) o se restan (retiro); en cesión, las que pasan al cesionario
    transferred_pct         numeric(7,4) CHECK (transferred_pct IS NULL OR (transferred_pct > 0 AND transferred_pct <= 100)),   -- cesión: puntos de participación que pasan al cesionario
    new_share_pct           numeric(7,4) CHECK (new_share_pct IS NULL OR (new_share_pct >= 0 AND new_share_pct <= 100)),         -- porcentaje resultante indicado (aportes, retiros y ajustes)
    share_pct_before        numeric(7,4),                  -- foto al aplicar (socio)
    share_pct_after         numeric(7,4),
    counterparty_share_pct_before numeric(7,4),            -- foto al aplicar (cesionario)
    counterparty_share_pct_after  numeric(7,4),
    fixed_asset_id          uuid,                          -- aporte en especie: activo aportado
    description             text,
    deed_reference          text,                          -- número de acta o escritura que respalda el movimiento
    attachment_id           uuid,                          -- acta / escritura / comprobante (core.attachments)
    fin_transaction_id      uuid,                          -- ingreso o salida de efectivo
    bank_movement_id        uuid,
    journal_entry_id        uuid,                          -- póliza contable
    approval_request_id     uuid,
    status                  text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','applied','void')),
    approved_at             timestamptz,
    applied_at              timestamptz,
    void_reason             text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, counterparty_partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, fixed_asset_id) REFERENCES acct.fixed_assets (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (movement_type NOT IN ('aportacion_efectivo','aportacion_especie','reinversion_utilidades','retiro_capital') OR amount > 0),
    CHECK ((movement_type = 'cesion_participacion') = (counterparty_partner_id IS NOT NULL)),
    CHECK (counterparty_partner_id IS NULL OR counterparty_partner_id <> partner_id),
    CHECK (movement_type <> 'cesion_participacion' OR transferred_pct IS NOT NULL),
    CHECK (movement_type <> 'ajuste_participacion' OR new_share_pct IS NOT NULL),
    CHECK (fixed_asset_id IS NULL OR movement_type = 'aportacion_especie'),
    CHECK (currency <> 'GTQ' OR fx_rate IS NULL OR fx_rate = 1),
    CHECK (status NOT IN ('approved','applied') OR (approval_request_id IS NOT NULL AND approved_at IS NOT NULL)),    -- mover capital exige aprobación humana
    CHECK (status <> 'applied' OR (applied_at IS NOT NULL AND (attachment_id IS NOT NULL OR deed_reference IS NOT NULL))), -- y un acta o documento de respaldo
    CHECK (status <> 'void' OR void_reason IS NOT NULL)
);
CREATE INDEX pcm_partner_idx ON fin.partner_capital_movements (tenant_id, partner_id, movement_date);
CREATE INDEX pcm_counterparty_idx ON fin.partner_capital_movements (tenant_id, counterparty_partner_id) WHERE counterparty_partner_id IS NOT NULL;
CREATE UNIQUE INDEX pcm_fin_txn_uq ON fin.partner_capital_movements (tenant_id, fin_transaction_id) WHERE fin_transaction_id IS NOT NULL;
CREATE UNIQUE INDEX pcm_bank_mov_uq ON fin.partner_capital_movements (tenant_id, bank_movement_id) WHERE bank_movement_id IS NOT NULL AND status <> 'void';

-- Participación de un socio en una fecha (reconstruida con las fotos de los movimientos aplicados)
CREATE OR REPLACE FUNCTION fin.partner_share_at(p_partner uuid, p_date date)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT CASE
           WHEN p.valid_from > p_date OR (p.valid_to IS NOT NULL AND p.valid_to < p_date) THEN 0
           ELSE COALESCE((SELECT CASE WHEN m.partner_id = p.id THEN m.share_pct_before ELSE m.counterparty_share_pct_before END
                            FROM fin.partner_capital_movements m
                           WHERE m.tenant_id = p.tenant_id AND m.status = 'applied' AND m.movement_date > p_date
                             AND (m.partner_id = p.id OR m.counterparty_partner_id = p.id)
                             AND CASE WHEN m.partner_id = p.id THEN m.share_pct_before ELSE m.counterparty_share_pct_before END IS NOT NULL
                           ORDER BY m.movement_date, m.applied_at LIMIT 1), p.share_pct)
         END
    FROM fin.partners p WHERE p.id = p_partner
$$;

-- Suma de las participaciones vigentes en una fecha (debe dar 100)
CREATE OR REPLACE FUNCTION fin.partner_shares_total(p_date date DEFAULT CURRENT_DATE)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT COALESCE(sum(fin.partner_share_at(p.id, p_date)), 0)
    FROM fin.partners p WHERE p.tenant_id = platform.current_tenant_id()
$$;

CREATE OR REPLACE FUNCTION fin.fn_partner_capital_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE p fin.partners%ROWTYPE; c fin.partners%ROWTYPE; v_new_pct numeric; v_new_shares numeric;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN
      RAISE EXCEPTION 'El movimiento de capital está % y no se borra (se anula con motivo)', OLD.status USING ERRCODE = 'PS003';
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'draft' THEN
      RAISE EXCEPTION 'Los movimientos de capital se crean en borrador' USING ERRCODE = 'PS003';
    END IF;
  ELSE
    IF OLD.status = 'void' THEN
      RAISE EXCEPTION 'El movimiento de capital está anulado y es inmutable' USING ERRCODE = 'PS003';
    END IF;
    IF OLD.status = 'applied' THEN
      -- aplicado: solo se pueden completar vínculos (póliza, transacción, banco)
      IF (to_jsonb(NEW) - ARRAY['updated_at','journal_entry_id','fin_transaction_id','bank_movement_id'])
         <> (to_jsonb(OLD) - ARRAY['updated_at','journal_entry_id','fin_transaction_id','bank_movement_id'])
         OR (OLD.journal_entry_id IS NOT NULL AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id)
         OR (OLD.fin_transaction_id IS NOT NULL AND NEW.fin_transaction_id IS DISTINCT FROM OLD.fin_transaction_id)
         OR (OLD.bank_movement_id IS NOT NULL AND NEW.bank_movement_id IS DISTINCT FROM OLD.bank_movement_id) THEN
        RAISE EXCEPTION 'El movimiento de capital ya fue aplicado: solo se completan sus vínculos' USING ERRCODE = 'PS003';
      END IF;
      RETURN NEW;
    END IF;
    IF OLD.status = 'approved' AND NEW.status = 'approved'
       AND (NEW.partner_id, NEW.counterparty_partner_id, NEW.movement_type, NEW.amount, NEW.transferred_pct, NEW.new_share_pct, NEW.shares_delta)
           IS DISTINCT FROM (OLD.partner_id, OLD.counterparty_partner_id, OLD.movement_type, OLD.amount, OLD.transferred_pct, OLD.new_share_pct, OLD.shares_delta) THEN
      RAISE EXCEPTION 'Movimiento aprobado: no se cambian partes, tipo, montos ni porcentajes' USING ERRCODE = 'PS003';
    END IF;
  END IF;

  IF NEW.amount_gtq IS NULL THEN
    NEW.amount_gtq := round(NEW.amount * COALESCE(NEW.fx_rate, 1), 2);
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.status IN ('approved','applied') AND OLD.status = 'draft' THEN
    PERFORM fin.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'El movimiento de capital');
    NEW.approved_at := COALESCE(NEW.approved_at, now());
  END IF;

  -- Efectos sobre fin.partners al aplicar
  IF TG_OP = 'UPDATE' AND NEW.status = 'applied' AND OLD.status <> 'applied' THEN
    SELECT * INTO p FROM fin.partners WHERE tenant_id = NEW.tenant_id AND id = NEW.partner_id FOR UPDATE;
    IF NEW.movement_date < p.valid_from OR (p.valid_to IS NOT NULL AND NEW.movement_date > p.valid_to) THEN
      RAISE EXCEPTION 'El socio % no está vigente el %', p.full_name, NEW.movement_date USING ERRCODE = 'PS006';
    END IF;
    NEW.share_pct_before := p.share_pct;
    NEW.applied_at := clock_timestamp();

    IF NEW.movement_type = 'cesion_participacion' THEN
      SELECT * INTO c FROM fin.partners WHERE tenant_id = NEW.tenant_id AND id = NEW.counterparty_partner_id FOR UPDATE;
      IF NEW.movement_date < c.valid_from OR (c.valid_to IS NOT NULL AND NEW.movement_date > c.valid_to) THEN
        RAISE EXCEPTION 'El cesionario % no está vigente el %', c.full_name, NEW.movement_date USING ERRCODE = 'PS006';
      END IF;
      IF NEW.transferred_pct > p.share_pct THEN
        RAISE EXCEPTION 'El cedente % tiene % %% y no puede ceder % %%', p.full_name, p.share_pct, NEW.transferred_pct USING ERRCODE = 'PS006';
      END IF;
      IF c.share_pct + NEW.transferred_pct > 100 THEN
        RAISE EXCEPTION 'La participación del cesionario superaría 100 %%' USING ERRCODE = 'PS006';
      END IF;
      v_new_shares := p.shares_held - COALESCE(NEW.shares_delta, 0);
      IF v_new_shares < 0 THEN
        RAISE EXCEPTION 'El cedente % no tiene suficientes acciones o cuotas (% disponibles)', p.full_name, p.shares_held USING ERRCODE = 'PS006';
      END IF;
      NEW.counterparty_share_pct_before := c.share_pct;
      NEW.counterparty_share_pct_after  := c.share_pct + NEW.transferred_pct;
      NEW.share_pct_after := p.share_pct - NEW.transferred_pct;
      UPDATE fin.partners SET share_pct = NEW.share_pct_after, shares_held = v_new_shares,
             valid_to = CASE WHEN NEW.share_pct_after = 0 THEN NEW.movement_date ELSE valid_to END
       WHERE tenant_id = p.tenant_id AND id = p.id;
      UPDATE fin.partners SET share_pct = NEW.counterparty_share_pct_after, shares_held = c.shares_held + COALESCE(NEW.shares_delta, 0)
       WHERE tenant_id = c.tenant_id AND id = c.id;
    ELSE
      v_new_pct := COALESCE(NEW.new_share_pct, p.share_pct);
      v_new_shares := p.shares_held + CASE WHEN NEW.movement_type = 'retiro_capital' THEN -ABS(COALESCE(NEW.shares_delta, 0))
                                           ELSE COALESCE(NEW.shares_delta, 0) END;
      IF v_new_shares < 0 THEN
        RAISE EXCEPTION 'El socio % quedaría con acciones o cuotas negativas', p.full_name USING ERRCODE = 'PS006';
      END IF;
      NEW.share_pct_after := v_new_pct;
      UPDATE fin.partners SET share_pct = v_new_pct, shares_held = v_new_shares,
             valid_to = CASE WHEN v_new_pct = 0 THEN NEW.movement_date ELSE valid_to END
       WHERE tenant_id = p.tenant_id AND id = p.id;
    END IF;
  END IF;

  IF NEW.status = 'void' AND TG_OP = 'UPDATE' AND OLD.status = 'approved' AND (NEW.fin_transaction_id IS NOT NULL) THEN
    RAISE EXCEPTION 'El movimiento ya tiene una transacción de efectivo ligada: no se anula' USING ERRCODE = 'PS003';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_partner_capital_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.partner_capital_movements
  FOR EACH ROW EXECUTE FUNCTION fin.fn_partner_capital_guard();

-- Registra el efectivo de un aporte (+) o de un retiro de capital (-) en el libro de caja
CREATE OR REPLACE FUNCTION fin.record_partner_capital_cash(p_movement_id uuid, p_money_account_id uuid,
                                                           p_account_id uuid DEFAULT NULL, p_bank_movement_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE m fin.partner_capital_movements%ROWTYPE; v_txn uuid; v_sign integer;
BEGIN
  SELECT * INTO m FROM fin.partner_capital_movements WHERE tenant_id = platform.current_tenant_id() AND id = p_movement_id;
  IF NOT FOUND OR m.status NOT IN ('approved','applied') THEN
    RAISE EXCEPTION 'El efectivo solo se registra para movimientos aprobados' USING ERRCODE = 'PS002';
  END IF;
  IF m.movement_type NOT IN ('aportacion_efectivo','retiro_capital') THEN
    RAISE EXCEPTION 'El tipo % no mueve efectivo', m.movement_type USING ERRCODE = 'PS003';
  END IF;
  IF m.fin_transaction_id IS NOT NULL THEN RETURN m.fin_transaction_id; END IF;
  v_sign := CASE WHEN m.movement_type = 'aportacion_efectivo' THEN 1 ELSE -1 END;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, business_date, amount, currency, fx_rate, amount_gtq, account_id,
         partner_id, description, reference, bank_movement_id, approval_request_id, status)
  VALUES (m.tenant_id, p_money_account_id, m.movement_date, m.movement_date, v_sign * m.amount, m.currency, m.fx_rate, v_sign * m.amount_gtq, p_account_id,
          m.partner_id, COALESCE(m.description, CASE WHEN v_sign = 1 THEN 'Aportación de capital' ELSE 'Retiro de capital' END),
          'CAP-' || left(m.id::text, 8), p_bank_movement_id, m.approval_request_id, 'cleared')
  RETURNING id INTO v_txn;
  UPDATE fin.partner_capital_movements SET fin_transaction_id = v_txn, bank_movement_id = COALESCE(p_bank_movement_id, bank_movement_id)
   WHERE tenant_id = m.tenant_id AND id = m.id;
  RETURN v_txn;
END $$;

-- ---------------------------------------------------------------------------
-- 2) Préstamos y cuenta corriente de socios
-- ---------------------------------------------------------------------------
CREATE TABLE fin.partner_loans (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    partner_id            uuid NOT NULL,
    loan_kind             text NOT NULL CHECK (loan_kind IN ('partner_to_company','company_to_partner','expense_reimbursement')),
                          -- partner_to_company: el socio presta a la sociedad (pasivo) · company_to_partner: la sociedad presta al socio (cuenta por cobrar)
                          -- expense_reimbursement: gasto pagado por el socio que la sociedad le debe reembolsar
    reference             text,
    description           text,
    principal_amount      core.money NOT NULL CHECK (principal_amount > 0),     -- monto pactado
    start_date            date NOT NULL DEFAULT CURRENT_DATE,
    due_date              date,
    interest_rate_pct     numeric(7,4) NOT NULL DEFAULT 0 CHECK (interest_rate_pct >= 0 AND interest_rate_pct <= 100),  -- anual, interés simple sobre saldo, base 365
    interest_accrued_through date,                                              -- hasta qué fecha se devengó interés
    principal_balance     core.money NOT NULL DEFAULT 0,                        -- saldo de capital (lo mantiene la base de datos)
    interest_balance      core.money NOT NULL DEFAULT 0,                        -- interés devengado y no pagado
    status                text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','settled','void')),
    approval_request_id   uuid,
    attachment_id         uuid,                                                 -- contrato o pagaré
    notes                 text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    CHECK (due_date IS NULL OR due_date >= start_date),
    CHECK (principal_balance >= 0 AND interest_balance >= 0),
    CHECK (status IN ('draft','void') OR loan_kind = 'expense_reimbursement' OR approval_request_id IS NOT NULL)   -- prestar o pedir prestado exige aprobación humana
);
CREATE INDEX partner_loans_partner_idx ON fin.partner_loans (tenant_id, partner_id, status);

CREATE TABLE fin.partner_loan_movements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    loan_id             uuid NOT NULL,
    movement_type       text NOT NULL CHECK (movement_type IN ('desembolso','gasto_pagado','abono_capital','condonacion','devengo_interes','pago_interes')),
    movement_date       date NOT NULL DEFAULT CURRENT_DATE,
    amount              core.money NOT NULL CHECK (amount > 0),
    description         text,
    account_id          uuid,                         -- gasto_pagado: categoría del gasto
    fel_document_id     uuid,                         -- gasto_pagado: factura del gasto
    attachment_id       uuid,
    fin_transaction_id  uuid,
    bank_movement_id    uuid,
    journal_entry_id    uuid,
    status              text NOT NULL DEFAULT 'posted' CHECK (status IN ('draft','posted','void')),
    void_reason         text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, loan_id) REFERENCES fin.partner_loans (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    CHECK (status <> 'void' OR void_reason IS NOT NULL),
    CHECK (movement_type = 'gasto_pagado' OR (account_id IS NULL AND fel_document_id IS NULL))
);
CREATE INDEX pl_mov_loan_idx ON fin.partner_loan_movements (tenant_id, loan_id, movement_date);
CREATE UNIQUE INDEX pl_mov_fin_txn_uq ON fin.partner_loan_movements (tenant_id, fin_transaction_id) WHERE fin_transaction_id IS NOT NULL;

-- Recalcula saldos (capital e interés) y el estado del préstamo
CREATE OR REPLACE FUNCTION fin.recompute_partner_loan(p_tenant uuid, p_loan uuid)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_p numeric; v_i numeric; v_has boolean; l fin.partner_loans%ROWTYPE;
BEGIN
  SELECT COALESCE(sum(CASE WHEN movement_type IN ('desembolso','gasto_pagado') THEN amount
                           WHEN movement_type IN ('abono_capital','condonacion') THEN -amount ELSE 0 END), 0),
         COALESCE(sum(CASE WHEN movement_type = 'devengo_interes' THEN amount WHEN movement_type = 'pago_interes' THEN -amount ELSE 0 END), 0),
         COALESCE(bool_or(movement_type IN ('desembolso','gasto_pagado')), false)
    INTO v_p, v_i, v_has
    FROM fin.partner_loan_movements WHERE tenant_id = p_tenant AND loan_id = p_loan AND status = 'posted';
  IF v_p < 0 THEN
    RAISE EXCEPTION 'Saldo de capital negativo (%): el abono o la condonación excede lo adeudado', v_p USING ERRCODE = 'PS005';
  END IF;
  IF v_i < 0 THEN
    RAISE EXCEPTION 'Saldo de interés negativo (%): el pago excede el interés devengado', v_i USING ERRCODE = 'PS005';
  END IF;
  PERFORM set_config('fin.loan_recompute', 'on', true);
  UPDATE fin.partner_loans
     SET principal_balance = v_p, interest_balance = v_i,
         status = CASE WHEN status IN ('active','settled') THEN CASE WHEN v_has AND v_p = 0 AND v_i = 0 THEN 'settled' ELSE 'active' END ELSE status END
   WHERE tenant_id = p_tenant AND id = p_loan;
  PERFORM set_config('fin.loan_recompute', 'off', true);
END $$;

CREATE OR REPLACE FUNCTION fin.fn_partner_loan_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' OR EXISTS (SELECT 1 FROM fin.partner_loan_movements m WHERE m.tenant_id = OLD.tenant_id AND m.loan_id = OLD.id) THEN
      RAISE EXCEPTION 'El préstamo está % o tiene movimientos: no se borra, se anula', OLD.status USING ERRCODE = 'PS003';
    END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.status NOT IN ('draft','active') THEN
      RAISE EXCEPTION 'Los préstamos se crean en borrador o activos' USING ERRCODE = 'PS003';
    END IF;
    IF NEW.principal_balance <> 0 OR NEW.interest_balance <> 0 THEN
      RAISE EXCEPTION 'Los saldos los calcula la base de datos desde los movimientos' USING ERRCODE = 'PS003';
    END IF;
  ELSE
    IF OLD.status = 'void' THEN
      RAISE EXCEPTION 'El préstamo está anulado y es inmutable' USING ERRCODE = 'PS003';
    END IF;
    IF COALESCE(current_setting('fin.loan_recompute', true), 'off') <> 'on'
       AND (NEW.principal_balance <> OLD.principal_balance OR NEW.interest_balance <> OLD.interest_balance) THEN
      RAISE EXCEPTION 'Los saldos los calcula la base de datos desde los movimientos' USING ERRCODE = 'PS003';
    END IF;
    IF OLD.status IN ('active','settled') AND (NEW.partner_id, NEW.loan_kind, NEW.principal_amount, NEW.interest_rate_pct, NEW.start_date)
         IS DISTINCT FROM (OLD.partner_id, OLD.loan_kind, OLD.principal_amount, OLD.interest_rate_pct, OLD.start_date) THEN
      RAISE EXCEPTION 'Préstamo activo: no se cambian socio, tipo, monto, tasa ni fecha de inicio' USING ERRCODE = 'PS003';
    END IF;
    IF NEW.status = 'void' AND (OLD.principal_balance <> 0 OR OLD.interest_balance <> 0 OR OLD.status = 'settled') THEN
      RAISE EXCEPTION 'No se anula un préstamo con saldo o saldado; se cancela con abonos o condonación' USING ERRCODE = 'PS005';
    END IF;
  END IF;
  IF NEW.status = 'active' AND (TG_OP = 'INSERT' OR OLD.status = 'draft') AND NEW.loan_kind <> 'expense_reimbursement' THEN
    PERFORM fin.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'El préstamo de socio');
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_partner_loan_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.partner_loans
  FOR EACH ROW EXECUTE FUNCTION fin.fn_partner_loan_guard();

CREATE OR REPLACE FUNCTION fin.fn_partner_loan_movement_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE l fin.partner_loans%ROWTYPE;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status = 'posted' THEN
      RAISE EXCEPTION 'Un movimiento contabilizado no se borra, se anula con motivo' USING ERRCODE = 'PS003';
    END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'void' THEN
      RAISE EXCEPTION 'El movimiento está anulado y es inmutable' USING ERRCODE = 'PS003';
    END IF;
    IF OLD.status = 'posted'
       AND ((to_jsonb(NEW) - ARRAY['updated_at','status','void_reason','journal_entry_id','fin_transaction_id','bank_movement_id'])
            <> (to_jsonb(OLD) - ARRAY['updated_at','status','void_reason','journal_entry_id','fin_transaction_id','bank_movement_id'])
            OR NEW.status NOT IN ('posted','void')
            OR (OLD.journal_entry_id IS NOT NULL AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id)
            OR (OLD.fin_transaction_id IS NOT NULL AND NEW.fin_transaction_id IS DISTINCT FROM OLD.fin_transaction_id)) THEN
      RAISE EXCEPTION 'Movimiento contabilizado: solo se completan vínculos o se anula con motivo' USING ERRCODE = 'PS003';
    END IF;
  END IF;
  SELECT * INTO l FROM fin.partner_loans WHERE tenant_id = NEW.tenant_id AND id = NEW.loan_id;
  IF NEW.status = 'posted' AND (TG_OP = 'INSERT' OR OLD.status = 'draft') AND l.status <> 'active' THEN
    RAISE EXCEPTION 'El préstamo está %: solo un préstamo activo recibe movimientos', l.status USING ERRCODE = 'PS005';
  END IF;
  IF l.loan_kind = 'expense_reimbursement' AND NEW.movement_type = 'desembolso' THEN
    RAISE EXCEPTION 'Un reembolso de gastos se origina con "gasto_pagado", no con "desembolso"' USING ERRCODE = 'PS005';
  END IF;
  IF l.loan_kind <> 'expense_reimbursement' AND NEW.movement_type = 'gasto_pagado' THEN
    RAISE EXCEPTION '"gasto_pagado" solo aplica a reembolsos de gastos' USING ERRCODE = 'PS005';
  END IF;
  IF l.loan_kind = 'expense_reimbursement' AND NEW.movement_type IN ('devengo_interes','pago_interes') THEN
    RAISE EXCEPTION 'Un reembolso de gastos no devenga interés' USING ERRCODE = 'PS005';
  END IF;
  IF NEW.movement_date < l.start_date THEN
    RAISE EXCEPTION 'El movimiento (%) es anterior al inicio del préstamo (%)', NEW.movement_date, l.start_date USING ERRCODE = 'PS005';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_partner_loan_movement_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.partner_loan_movements
  FOR EACH ROW EXECUTE FUNCTION fin.fn_partner_loan_movement_guard();

CREATE OR REPLACE FUNCTION fin.fn_partner_loan_movement_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM fin.recompute_partner_loan(OLD.tenant_id, OLD.loan_id);
  ELSE
    PERFORM fin.recompute_partner_loan(NEW.tenant_id, NEW.loan_id);
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_partner_loan_movement_after AFTER INSERT OR UPDATE OR DELETE ON fin.partner_loan_movements
  FOR EACH ROW EXECUTE FUNCTION fin.fn_partner_loan_movement_after();

-- Devenga interés simple (base 365) sobre el saldo diario de capital desde el último devengo
CREATE OR REPLACE FUNCTION fin.accrue_partner_loan_interest(p_loan_id uuid, p_through date)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE l fin.partner_loans%ROWTYPE; v_from date; v_int numeric; v_mov uuid;
BEGIN
  SELECT * INTO l FROM fin.partner_loans WHERE tenant_id = platform.current_tenant_id() AND id = p_loan_id;
  IF NOT FOUND OR l.status <> 'active' THEN
    RAISE EXCEPTION 'Solo un préstamo activo devenga interés' USING ERRCODE = 'PS005';
  END IF;
  v_from := COALESCE(l.interest_accrued_through, l.start_date);
  IF p_through <= v_from THEN RETURN NULL; END IF;
  SELECT round(COALESCE(sum(b.bal), 0) * l.interest_rate_pct / 100 / 365, 2) INTO v_int
    FROM (SELECT (SELECT COALESCE(sum(CASE WHEN m.movement_type IN ('desembolso','gasto_pagado') THEN m.amount
                                           WHEN m.movement_type IN ('abono_capital','condonacion') THEN -m.amount ELSE 0 END), 0)
                    FROM fin.partner_loan_movements m
                   WHERE m.tenant_id = l.tenant_id AND m.loan_id = l.id AND m.status = 'posted' AND m.movement_date <= d::date) AS bal
            FROM generate_series(v_from, p_through - 1, interval '1 day') d) b;
  UPDATE fin.partner_loans SET interest_accrued_through = p_through WHERE tenant_id = l.tenant_id AND id = l.id;
  IF v_int > 0 THEN
    INSERT INTO fin.partner_loan_movements (tenant_id, loan_id, movement_type, movement_date, amount, description)
    VALUES (l.tenant_id, l.id, 'devengo_interes', p_through, v_int,
            'Interés ' || l.interest_rate_pct || ' % anual del ' || v_from || ' al ' || p_through)
    RETURNING id INTO v_mov;
  END IF;
  RETURN v_mov;
END $$;

-- Registra el efectivo de un movimiento de préstamo (desembolso, abono o pago de interés)
CREATE OR REPLACE FUNCTION fin.record_partner_loan_cash(p_movement_id uuid, p_money_account_id uuid,
                                                        p_account_id uuid DEFAULT NULL, p_bank_movement_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE m fin.partner_loan_movements%ROWTYPE; l fin.partner_loans%ROWTYPE; v_txn uuid; v_sign integer;
BEGIN
  SELECT * INTO m FROM fin.partner_loan_movements WHERE tenant_id = platform.current_tenant_id() AND id = p_movement_id;
  IF NOT FOUND OR m.status <> 'posted' THEN RAISE EXCEPTION 'Movimiento inexistente o no contabilizado' USING ERRCODE = 'PS005'; END IF;
  IF m.movement_type NOT IN ('desembolso','abono_capital','pago_interes') THEN
    RAISE EXCEPTION 'El tipo % no mueve efectivo', m.movement_type USING ERRCODE = 'PS005';
  END IF;
  IF m.fin_transaction_id IS NOT NULL THEN RETURN m.fin_transaction_id; END IF;
  SELECT * INTO l FROM fin.partner_loans WHERE tenant_id = m.tenant_id AND id = m.loan_id;
  -- entra efectivo cuando el socio presta (desembolso) o cuando el socio paga a la sociedad (abono/interés de un préstamo a socio)
  v_sign := CASE WHEN l.loan_kind = 'partner_to_company' AND m.movement_type = 'desembolso' THEN 1
                 WHEN l.loan_kind = 'company_to_partner' AND m.movement_type IN ('abono_capital','pago_interes') THEN 1
                 ELSE -1 END;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, business_date, amount, amount_gtq, account_id, partner_id,
         description, reference, bank_movement_id, status)
  VALUES (m.tenant_id, p_money_account_id, m.movement_date, m.movement_date, v_sign * m.amount, v_sign * m.amount, p_account_id, l.partner_id,
          COALESCE(m.description, m.movement_type || ' préstamo de socio'), 'PSL-' || left(m.id::text, 8), p_bank_movement_id, 'cleared')
  RETURNING id INTO v_txn;
  UPDATE fin.partner_loan_movements SET fin_transaction_id = v_txn, bank_movement_id = COALESCE(p_bank_movement_id, bank_movement_id)
   WHERE tenant_id = m.tenant_id AND id = m.id;
  RETURN v_txn;
END $$;

-- ---------------------------------------------------------------------------
-- 3) Distribución de utilidades: corridas, líneas por socio y pagos
--    fin.profit_distributions se conserva (una fila por socio y periodo) y se
--    sincroniza desde las líneas, así los reportes anteriores siguen funcionando.
-- ---------------------------------------------------------------------------
CREATE TABLE fin.distribution_runs (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    run_number           integer,                    -- correlativo por negocio (lo asigna el trigger)
    period_kind          text NOT NULL DEFAULT 'year' CHECK (period_kind IN ('month','quarter','year','custom')),
    period_from          date NOT NULL,
    period_to            date NOT NULL,
    cutoff_date          date NOT NULL,              -- fecha de corte de las participaciones (por defecto period_to)
    net_profit           core.money NOT NULL CHECK (net_profit >= 0),   -- utilidad neta del periodo
    net_profit_source    text NOT NULL DEFAULT 'manual' CHECK (net_profit_source IN ('ledger','manual')),
    loss_absorbed        core.money NOT NULL DEFAULT 0 CHECK (loss_absorbed >= 0),   -- pérdidas de ejercicios anteriores que se absorben antes de repartir
    legal_reserve_pct    numeric(6,3) NOT NULL DEFAULT 5 CHECK (legal_reserve_pct >= 0 AND legal_reserve_pct <= 100),
    legal_reserve_amount core.money GENERATED ALWAYS AS (round((net_profit - loss_absorbed) * legal_reserve_pct / 100, 2)) STORED,
    retain_pct           numeric(6,3) NOT NULL DEFAULT 0 CHECK (retain_pct >= 0 AND retain_pct <= 100),   -- % de lo disponible que se retiene o reinvierte
    distributable_amount core.money GENERATED ALWAYS AS (
                           round(((net_profit - loss_absorbed) - round((net_profit - loss_absorbed) * legal_reserve_pct / 100, 2)) * (100 - retain_pct) / 100, 2)) STORED,
    retained_amount      core.money GENERATED ALWAYS AS (
                           (net_profit - loss_absorbed) - round((net_profit - loss_absorbed) * legal_reserve_pct / 100, 2)
                           - round(((net_profit - loss_absorbed) - round((net_profit - loss_absorbed) * legal_reserve_pct / 100, 2)) * (100 - retain_pct) / 100, 2)) STORED,
    dividend_isr_pct     numeric(6,3) NOT NULL DEFAULT 5 CHECK (dividend_isr_pct >= 0 AND dividend_isr_pct <= 100),
    status               text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','partial','paid','void')),
    approval_request_id  uuid,
    assembly_reference   text,                       -- acta de asamblea que decreta los dividendos
    attachment_id        uuid,
    approved_at          timestamptz,
    paid_at              timestamptz,
    journal_entry_id     uuid,                       -- póliza de aplicación de la utilidad (reserva, dividendos por pagar, ISR)
    void_reason          text,
    notes                text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    UNIQUE (tenant_id, run_number),
    CHECK (period_to >= period_from),
    CHECK (cutoff_date >= period_from),
    CHECK (loss_absorbed <= net_profit),
    CHECK (status NOT IN ('approved','partial','paid') OR (approval_request_id IS NOT NULL AND approved_at IS NOT NULL
                                                          AND (assembly_reference IS NOT NULL OR attachment_id IS NOT NULL))),   -- dividendos: aprobación humana y acta
    CHECK (status <> 'paid' OR paid_at IS NOT NULL),
    CHECK (status <> 'void' OR void_reason IS NOT NULL)
);
CREATE UNIQUE INDEX dist_runs_period_uq ON fin.distribution_runs (tenant_id, period_from, period_to) WHERE status <> 'void';
CREATE INDEX dist_runs_status_idx ON fin.distribution_runs (tenant_id, status, period_to DESC);

CREATE TABLE fin.distribution_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    run_id                   uuid NOT NULL,
    partner_id               uuid NOT NULL,
    share_pct                numeric(7,4) NOT NULL CHECK (share_pct > 0 AND share_pct <= 100),   -- participación vigente en la fecha de corte
    gross_amount             core.money NOT NULL CHECK (gross_amount >= 0),
    isr_pct                  numeric(6,3) NOT NULL CHECK (isr_pct >= 0 AND isr_pct <= 100),
    isr_withheld_amount      core.money GENERATED ALWAYS AS (round(gross_amount * isr_pct / 100, 2)) STORED,
    net_amount               core.money GENERATED ALWAYS AS (gross_amount - round(gross_amount * isr_pct / 100, 2)) STORED,
    status                   text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','void')),
    payment_date             date,
    paid_at                  timestamptz,
    payment_money_account_id uuid,
    fin_transaction_id       uuid,                   -- pago real en el libro de caja
    bank_movement_id         uuid,                   -- pago real en el banco
    journal_entry_id         uuid,                   -- póliza del pago
    profit_distribution_id   uuid,                   -- fila equivalente en fin.profit_distributions
    notes                    text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, run_id) REFERENCES fin.distribution_runs (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, payment_money_account_id) REFERENCES fin.money_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    UNIQUE (tenant_id, run_id, partner_id),
    CHECK (status <> 'paid' OR (paid_at IS NOT NULL AND payment_date IS NOT NULL AND (fin_transaction_id IS NOT NULL OR bank_movement_id IS NOT NULL)))
);
CREATE INDEX dist_lines_partner_idx ON fin.distribution_lines (tenant_id, partner_id, status);
CREATE UNIQUE INDEX dist_lines_fin_txn_uq ON fin.distribution_lines (tenant_id, fin_transaction_id) WHERE fin_transaction_id IS NOT NULL;

-- Integración con la tabla anterior (una fila por socio y periodo)
ALTER TABLE fin.profit_distributions ADD COLUMN distribution_run_id uuid;
ALTER TABLE fin.profit_distributions ADD COLUMN isr_withheld core.money NOT NULL DEFAULT 0;
ALTER TABLE fin.profit_distributions ADD FOREIGN KEY (tenant_id, distribution_run_id) REFERENCES fin.distribution_runs (tenant_id, id);
ALTER TABLE fin.distribution_lines ADD FOREIGN KEY (tenant_id, profit_distribution_id) REFERENCES fin.profit_distributions (tenant_id, id);
CREATE INDEX profit_distributions_run_idx ON fin.profit_distributions (tenant_id, distribution_run_id) WHERE distribution_run_id IS NOT NULL;

CREATE OR REPLACE FUNCTION fin.fn_distribution_run_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_sum numeric; v_n integer; v_total numeric; v_bad integer; v_dist numeric;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN
      RAISE EXCEPTION 'La corrida de distribución está %: no se borra, se anula con motivo', OLD.status USING ERRCODE = 'PS003';
    END IF;
    DELETE FROM fin.distribution_lines WHERE tenant_id = OLD.tenant_id AND run_id = OLD.id;   -- su trigger limpia fin.profit_distributions
    RETURN OLD;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'draft' THEN
      RAISE EXCEPTION 'Las corridas de distribución se crean en borrador' USING ERRCODE = 'PS003';
    END IF;
    IF NEW.run_number IS NULL THEN
      SELECT COALESCE(max(run_number), 0) + 1 INTO NEW.run_number FROM fin.distribution_runs WHERE tenant_id = NEW.tenant_id;
    END IF;
    NEW.cutoff_date := COALESCE(NEW.cutoff_date, NEW.period_to);
    RETURN NEW;
  END IF;

  IF OLD.status IN ('paid','void') THEN
    IF (to_jsonb(NEW) - ARRAY['updated_at','journal_entry_id','legal_reserve_amount','distributable_amount','retained_amount']) <> (to_jsonb(OLD) - ARRAY['updated_at','journal_entry_id','legal_reserve_amount','distributable_amount','retained_amount'])
       OR (OLD.journal_entry_id IS NOT NULL AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id) THEN
      RAISE EXCEPTION 'La corrida % está % y es inmutable', OLD.run_number, OLD.status USING ERRCODE = 'PS003';
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.status IN ('approved','partial')
     AND (NEW.period_kind, NEW.period_from, NEW.period_to, NEW.cutoff_date, NEW.net_profit, NEW.loss_absorbed, NEW.legal_reserve_pct,
          NEW.retain_pct, NEW.dividend_isr_pct, NEW.approval_request_id)
         IS DISTINCT FROM
         (OLD.period_kind, OLD.period_from, OLD.period_to, OLD.cutoff_date, OLD.net_profit, OLD.loss_absorbed, OLD.legal_reserve_pct,
          OLD.retain_pct, OLD.dividend_isr_pct, OLD.approval_request_id) THEN
    RAISE EXCEPTION 'Corrida aprobada: no se cambian periodo, utilidad, reserva, retención ni ISR' USING ERRCODE = 'PS003';
  END IF;

  -- estados partial/paid solo los fija el pago de las líneas (trigger anidado)
  IF NEW.status IN ('partial','paid') AND OLD.status <> NEW.status AND pg_trigger_depth() < 2 THEN
    RAISE EXCEPTION 'El estado % se alcanza pagando las líneas de cada socio', NEW.status USING ERRCODE = 'PS003';
  END IF;

  IF NEW.status = 'approved' AND OLD.status = 'draft' THEN
    PERFORM fin.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'La distribución de utilidades');
    SELECT COALESCE(sum(gross_amount), 0), count(*) INTO v_sum, v_n
      FROM fin.distribution_lines WHERE tenant_id = NEW.tenant_id AND run_id = NEW.id AND status <> 'void';
    -- las columnas generadas aún no están calculadas en un trigger BEFORE: se recalcula el monto distribuible
    v_dist := round(((NEW.net_profit - NEW.loss_absorbed) - round((NEW.net_profit - NEW.loss_absorbed) * NEW.legal_reserve_pct / 100, 2))
                    * (100 - NEW.retain_pct) / 100, 2);
    IF v_n = 0 OR v_dist <= 0 THEN
      RAISE EXCEPTION 'La corrida no tiene monto distribuible o líneas por socio' USING ERRCODE = 'PS004';
    END IF;
    IF v_sum <> v_dist THEN
      RAISE EXCEPTION 'Las líneas suman Q% pero lo distribuible es Q%', v_sum, v_dist USING ERRCODE = 'PS004';
    END IF;
    v_total := fin.partner_shares_total(NEW.cutoff_date);
    IF abs(v_total - 100) > 0.0001 THEN
      RAISE EXCEPTION 'Las participaciones vigentes al % suman % %%, no 100 %%', NEW.cutoff_date, v_total USING ERRCODE = 'PS001';
    END IF;
    SELECT count(*) INTO v_bad FROM fin.distribution_lines l
     WHERE l.tenant_id = NEW.tenant_id AND l.run_id = NEW.id AND l.status <> 'void'
       AND abs(l.share_pct - fin.partner_share_at(l.partner_id, NEW.cutoff_date)) > 0.0001;
    IF v_bad > 0 THEN
      RAISE EXCEPTION 'La participación de % socio(s) cambió desde que se calcularon las líneas: recalcular la corrida', v_bad USING ERRCODE = 'PS004';
    END IF;
    NEW.approved_at := COALESCE(NEW.approved_at, now());
  END IF;
  IF NEW.status = 'paid' AND OLD.status <> 'paid' THEN
    NEW.paid_at := COALESCE(NEW.paid_at, now());
  END IF;
  IF NEW.status = 'void' THEN
    IF EXISTS (SELECT 1 FROM fin.distribution_lines l WHERE l.tenant_id = NEW.tenant_id AND l.run_id = NEW.id AND l.status = 'paid') THEN
      RAISE EXCEPTION 'La corrida tiene pagos realizados: no se anula' USING ERRCODE = 'PS003';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_distribution_run_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.distribution_runs
  FOR EACH ROW EXECUTE FUNCTION fin.fn_distribution_run_guard();

CREATE OR REPLACE FUNCTION fin.fn_distribution_run_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'void' AND OLD.status <> 'void' THEN
    UPDATE fin.distribution_lines SET status = 'void' WHERE tenant_id = NEW.tenant_id AND run_id = NEW.id AND status = 'pending';
  ELSIF NEW.status = 'approved' AND OLD.status = 'draft' THEN
    UPDATE fin.profit_distributions SET status = 'approved', approval_request_id = NEW.approval_request_id
     WHERE tenant_id = NEW.tenant_id AND distribution_run_id = NEW.id AND status = 'calculated';
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_distribution_run_after AFTER UPDATE OF status ON fin.distribution_runs
  FOR EACH ROW EXECUTE FUNCTION fin.fn_distribution_run_after();

CREATE OR REPLACE FUNCTION fin.fn_distribution_line_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r fin.distribution_runs%ROWTYPE; v_tenant uuid; v_run uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN v_tenant := OLD.tenant_id; v_run := OLD.run_id; ELSE v_tenant := NEW.tenant_id; v_run := NEW.run_id; END IF;
  SELECT * INTO r FROM fin.distribution_runs WHERE tenant_id = v_tenant AND id = v_run;
  IF TG_OP = 'DELETE' THEN
    IF r.status <> 'draft' AND r.id IS NOT NULL THEN
      RAISE EXCEPTION 'La corrida está %: sus líneas no se borran', r.status USING ERRCODE = 'PS003';
    END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'INSERT' THEN
    IF r.status <> 'draft' THEN
      RAISE EXCEPTION 'Solo se agregan líneas a una corrida en borrador' USING ERRCODE = 'PS003';
    END IF;
    NEW.isr_pct := COALESCE(NEW.isr_pct, r.dividend_isr_pct);
    RETURN NEW;
  END IF;
  -- UPDATE
  IF OLD.status IN ('paid','void') THEN
    IF (to_jsonb(NEW) - ARRAY['updated_at','journal_entry_id','profit_distribution_id','isr_withheld_amount','net_amount']) <> (to_jsonb(OLD) - ARRAY['updated_at','journal_entry_id','profit_distribution_id','isr_withheld_amount','net_amount']) THEN
      RAISE EXCEPTION 'La línea está % y es inmutable', OLD.status USING ERRCODE = 'PS003';
    END IF;
    RETURN NEW;
  END IF;
  IF r.status = 'draft' THEN
    IF NEW.status <> 'pending' THEN
      RAISE EXCEPTION 'No se paga una línea de una corrida que no está aprobada' USING ERRCODE = 'PS004';
    END IF;
    RETURN NEW;
  END IF;
  -- corrida aprobada o parcial: solo pagos (o anulación en cascada)
  IF NEW.status = 'void' AND r.status = 'void' THEN RETURN NEW; END IF;
  IF (NEW.run_id, NEW.partner_id, NEW.share_pct, NEW.gross_amount, NEW.isr_pct)
       IS DISTINCT FROM (OLD.run_id, OLD.partner_id, OLD.share_pct, OLD.gross_amount, OLD.isr_pct) THEN
    RAISE EXCEPTION 'Corrida aprobada: no se editan socio, participación ni montos de la línea' USING ERRCODE = 'PS003';
  END IF;
  IF NEW.status = 'paid' THEN
    IF r.status NOT IN ('approved','partial') THEN
      RAISE EXCEPTION 'La corrida debe estar aprobada para pagar a los socios (estado %)', r.status USING ERRCODE = 'PS004';
    END IF;
    NEW.paid_at := COALESCE(NEW.paid_at, now());
    NEW.payment_date := COALESCE(NEW.payment_date, CURRENT_DATE);
  ELSIF NEW.status = 'void' THEN
    RAISE EXCEPTION 'Una línea no se anula suelta: se anula la corrida' USING ERRCODE = 'PS003';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_distribution_line_guard BEFORE INSERT OR UPDATE OR DELETE ON fin.distribution_lines
  FOR EACH ROW EXECUTE FUNCTION fin.fn_distribution_line_guard();

-- Sincroniza fin.profit_distributions y el estado de la corrida cuando cambian las líneas
CREATE OR REPLACE FUNCTION fin.fn_distribution_line_after()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r fin.distribution_runs%ROWTYPE; v_pd uuid; v_pending integer; v_paid integer;
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM fin.profit_distributions WHERE tenant_id = OLD.tenant_id AND id = OLD.profit_distribution_id;
    RETURN NULL;
  END IF;
  SELECT * INTO r FROM fin.distribution_runs WHERE tenant_id = NEW.tenant_id AND id = NEW.run_id;
  IF NEW.status = 'void' THEN
    IF NEW.profit_distribution_id IS NOT NULL THEN
      UPDATE fin.distribution_lines SET profit_distribution_id = NULL WHERE tenant_id = NEW.tenant_id AND id = NEW.id;
      DELETE FROM fin.profit_distributions WHERE tenant_id = NEW.tenant_id AND id = NEW.profit_distribution_id;
    END IF;
    RETURN NULL;
  END IF;
  INSERT INTO fin.profit_distributions AS pd (tenant_id, period_from, period_to, net_profit, distributable_pct, distributable_amount,
         partner_id, partner_amount, paid_amount, isr_withheld, status, approval_request_id, distribution_run_id)
  VALUES (NEW.tenant_id, r.period_from, r.period_to, r.net_profit,
          CASE WHEN r.net_profit > 0 THEN round(100 * r.distributable_amount / r.net_profit, 3) ELSE 0 END,
          r.distributable_amount, NEW.partner_id, NEW.gross_amount,
          CASE WHEN NEW.status = 'paid' THEN NEW.gross_amount ELSE 0 END, NEW.isr_withheld_amount,
          CASE WHEN NEW.status = 'paid' THEN 'paid' WHEN r.status = 'draft' THEN 'calculated' ELSE 'approved' END,
          r.approval_request_id, r.id)
  ON CONFLICT (tenant_id, period_from, period_to, partner_id) DO UPDATE
     SET net_profit = EXCLUDED.net_profit, distributable_pct = EXCLUDED.distributable_pct, distributable_amount = EXCLUDED.distributable_amount,
         partner_amount = EXCLUDED.partner_amount, paid_amount = EXCLUDED.paid_amount, isr_withheld = EXCLUDED.isr_withheld,
         status = EXCLUDED.status, approval_request_id = EXCLUDED.approval_request_id, distribution_run_id = EXCLUDED.distribution_run_id
  RETURNING pd.id INTO v_pd;
  IF NEW.profit_distribution_id IS DISTINCT FROM v_pd THEN
    UPDATE fin.distribution_lines SET profit_distribution_id = v_pd WHERE tenant_id = NEW.tenant_id AND id = NEW.id;
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.status = 'paid' AND OLD.status <> 'paid' THEN
    SELECT count(*) FILTER (WHERE status = 'pending'), count(*) FILTER (WHERE status = 'paid') INTO v_pending, v_paid
      FROM fin.distribution_lines WHERE tenant_id = NEW.tenant_id AND run_id = NEW.run_id;
    UPDATE fin.distribution_runs SET status = CASE WHEN v_pending = 0 THEN 'paid' ELSE 'partial' END
     WHERE tenant_id = NEW.tenant_id AND id = NEW.run_id AND status IN ('approved','partial');
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_distribution_line_after AFTER INSERT OR UPDATE OR DELETE ON fin.distribution_lines
  FOR EACH ROW EXECUTE FUNCTION fin.fn_distribution_line_after();

-- Utilidad neta del ledger contable (pólizas contabilizadas, sin cierres) entre dos fechas
CREATE OR REPLACE FUNCTION fin.ledger_net_profit(p_from date, p_to date)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT sum(l.credit_gtq - l.debit_gtq)
    FROM acct.journal_lines l
    JOIN acct.journal_entries e ON e.tenant_id = l.tenant_id AND e.id = l.journal_entry_id
    JOIN fin.accounts a         ON a.tenant_id = l.tenant_id AND a.id = l.account_id
   WHERE l.tenant_id = platform.current_tenant_id()
     AND e.status IN ('posted','reversed') AND e.entry_type <> 'cierre'
     AND e.entry_date BETWEEN p_from AND p_to
     AND a.account_class IN ('income','cogs','expense')
$$;

-- Arma una corrida en borrador: utilidad (ledger o manual), reserva legal, retención/reinversión,
-- participaciones vigentes en la fecha de corte (deben sumar 100 %) y una línea por socio.
CREATE OR REPLACE FUNCTION fin.build_distribution_run(p_period_from date, p_period_to date, p_period_kind text DEFAULT 'year',
        p_net_profit numeric DEFAULT NULL, p_retain_pct numeric DEFAULT 0, p_cutoff date DEFAULT NULL,
        p_loss_absorbed numeric DEFAULT 0, p_legal_reserve_pct numeric DEFAULT NULL, p_dividend_isr_pct numeric DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE
  v_t uuid := platform.current_tenant_id(); v_cut date := COALESCE(p_cutoff, p_period_to);
  v_profit numeric; v_src text; v_total numeric; v_run uuid; v_dist numeric; v_assigned numeric := 0; v_gross numeric;
  r record; v_biggest uuid; v_big numeric := -1;
BEGIN
  IF p_net_profit IS NULL THEN
    v_profit := fin.ledger_net_profit(p_period_from, p_period_to); v_src := 'ledger';
    IF v_profit IS NULL THEN
      RAISE EXCEPTION 'No hay pólizas contabilizadas entre % y %: indique la utilidad neta manualmente', p_period_from, p_period_to USING ERRCODE = 'PS004';
    END IF;
  ELSE
    v_profit := p_net_profit; v_src := 'manual';
  END IF;
  IF v_profit <= 0 THEN
    RAISE EXCEPTION 'No hay utilidad neta que distribuir en el periodo (Q%)', v_profit USING ERRCODE = 'PS004';
  END IF;
  v_total := fin.partner_shares_total(v_cut);
  IF abs(v_total - 100) > 0.0001 THEN
    RAISE EXCEPTION 'Las participaciones vigentes al % suman % %%, no 100 %%', v_cut, v_total USING ERRCODE = 'PS001';
  END IF;

  INSERT INTO fin.distribution_runs (tenant_id, period_kind, period_from, period_to, cutoff_date, net_profit, net_profit_source,
         loss_absorbed, legal_reserve_pct, retain_pct, dividend_isr_pct)
  VALUES (v_t, p_period_kind, p_period_from, p_period_to, v_cut, round(v_profit, 2), v_src, p_loss_absorbed,
          COALESCE(p_legal_reserve_pct, acct.statutory_rate('reserva_legal', v_cut)),
          p_retain_pct, COALESCE(p_dividend_isr_pct, acct.statutory_rate('isr_dividendos', v_cut)))
  RETURNING id, distributable_amount INTO v_run, v_dist;
  IF v_dist <= 0 THEN
    RAISE EXCEPTION 'Después de pérdidas, reserva legal y retención no queda monto distribuible' USING ERRCODE = 'PS004';
  END IF;

  FOR r IN SELECT p.id, fin.partner_share_at(p.id, v_cut) AS pct FROM fin.partners p
            WHERE p.tenant_id = v_t AND fin.partner_share_at(p.id, v_cut) > 0 ORDER BY p.full_name LOOP
    v_gross := round(v_dist * r.pct / 100, 2);
    v_assigned := v_assigned + v_gross;
    IF r.pct > v_big THEN v_big := r.pct; v_biggest := r.id; END IF;
    INSERT INTO fin.distribution_lines (tenant_id, run_id, partner_id, share_pct, gross_amount, isr_pct)
    VALUES (v_t, v_run, r.id, r.pct, v_gross, (SELECT dividend_isr_pct FROM fin.distribution_runs WHERE tenant_id = v_t AND id = v_run));
  END LOOP;
  IF v_assigned <> v_dist THEN     -- el redondeo se absorbe en el socio con mayor participación
    UPDATE fin.distribution_lines SET gross_amount = gross_amount + (v_dist - v_assigned)
     WHERE tenant_id = v_t AND run_id = v_run AND partner_id = v_biggest;
  END IF;
  RETURN v_run;
END $$;

-- Paga la línea de un socio: egreso neto en el libro de caja (el ISR retenido queda por enterar a SAT)
CREATE OR REPLACE FUNCTION fin.pay_distribution_line(p_line_id uuid, p_money_account_id uuid, p_payment_date date DEFAULT CURRENT_DATE,
                                                     p_bank_movement_id uuid DEFAULT NULL, p_account_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE l fin.distribution_lines%ROWTYPE; r fin.distribution_runs%ROWTYPE; v_txn uuid; v_acct uuid := p_account_id;
BEGIN
  SELECT * INTO l FROM fin.distribution_lines WHERE tenant_id = platform.current_tenant_id() AND id = p_line_id;
  IF NOT FOUND OR l.status <> 'pending' THEN
    RAISE EXCEPTION 'La línea no existe o ya fue pagada' USING ERRCODE = 'PS004';
  END IF;
  SELECT * INTO r FROM fin.distribution_runs WHERE tenant_id = l.tenant_id AND id = l.run_id;
  IF r.status NOT IN ('approved','partial') THEN
    RAISE EXCEPTION 'La corrida % está %: debe estar aprobada para pagar', r.run_number, r.status USING ERRCODE = 'PS004';
  END IF;
  IF v_acct IS NULL THEN
    SELECT a.id INTO v_acct FROM fin.accounts a
     WHERE a.tenant_id = l.tenant_id AND a.pl_group = 'utilidades' AND a.allow_posting AND a.is_active ORDER BY a.code LIMIT 1;
  END IF;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, business_date, amount, amount_gtq, account_id, partner_id,
         description, reference, bank_movement_id, approval_request_id, status)
  VALUES (l.tenant_id, p_money_account_id, p_payment_date, p_payment_date, -l.net_amount, -l.net_amount, v_acct, l.partner_id,
          'Dividendos corrida #' || r.run_number || ' (ISR retenido Q' || l.isr_withheld_amount || ')',
          'DIV-' || r.run_number || '-' || left(l.partner_id::text, 8), p_bank_movement_id, r.approval_request_id, 'cleared')
  RETURNING id INTO v_txn;
  UPDATE fin.distribution_lines
     SET status = 'paid', payment_date = p_payment_date, payment_money_account_id = p_money_account_id,
         fin_transaction_id = v_txn, bank_movement_id = COALESCE(p_bank_movement_id, bank_movement_id)
   WHERE tenant_id = l.tenant_id AND id = l.id;
  RETURN v_txn;
END $$;

-- Crea en borrador la póliza de aplicación de la utilidad:
--   Debe  Resultados acumulados (reserva + dividendos brutos)
--   Haber Reserva legal · Dividendos por pagar (neto, por socio) · ISR dividendos por pagar
-- p_accounts: {"retained_earnings":"<id>","legal_reserve":"<id>","dividends_payable":"<id>","isr_dividends_payable":"<id>"}
CREATE OR REPLACE FUNCTION fin.build_distribution_journal(p_run_id uuid, p_accounts jsonb, p_entry_date date DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE r fin.distribution_runs%ROWTYPE; v_entry uuid; v_n integer := 1; v_gross numeric; v_isr numeric; l record;
BEGIN
  SELECT * INTO r FROM fin.distribution_runs WHERE tenant_id = platform.current_tenant_id() AND id = p_run_id;
  IF NOT FOUND OR r.status NOT IN ('approved','partial','paid') THEN
    RAISE EXCEPTION 'La póliza se prepara para corridas aprobadas' USING ERRCODE = 'PS004';
  END IF;
  IF r.journal_entry_id IS NOT NULL THEN RETURN r.journal_entry_id; END IF;
  SELECT sum(gross_amount), sum(isr_withheld_amount) INTO v_gross, v_isr
    FROM fin.distribution_lines WHERE tenant_id = r.tenant_id AND run_id = r.id AND status <> 'void';
  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description, source_table, source_id, approval_request_id)
  VALUES (r.tenant_id, 'diario', COALESCE(p_entry_date, r.approved_at::date), 'Aplicación de utilidades corrida #' || r.run_number,
          'fin.distribution_runs', r.id, r.approval_request_id)
  RETURNING id INTO v_entry;
  INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit)
  VALUES (r.tenant_id, v_entry, v_n, (p_accounts->>'retained_earnings')::uuid, 'Utilidades del periodo aplicadas', r.legal_reserve_amount + v_gross, 0);
  IF r.legal_reserve_amount > 0 THEN
    v_n := v_n + 1;
    INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit)
    VALUES (r.tenant_id, v_entry, v_n, (p_accounts->>'legal_reserve')::uuid, 'Reserva legal', 0, r.legal_reserve_amount);
  END IF;
  FOR l IN SELECT partner_id, net_amount FROM fin.distribution_lines
            WHERE tenant_id = r.tenant_id AND run_id = r.id AND status <> 'void' AND net_amount > 0 ORDER BY partner_id LOOP
    v_n := v_n + 1;
    INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit, partner_id)
    VALUES (r.tenant_id, v_entry, v_n, (p_accounts->>'dividends_payable')::uuid, 'Dividendo neto por pagar', 0, l.net_amount, l.partner_id);
  END LOOP;
  IF v_isr > 0 THEN
    v_n := v_n + 1;
    INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, description, debit, credit)
    VALUES (r.tenant_id, v_entry, v_n, (p_accounts->>'isr_dividends_payable')::uuid, 'ISR retenido sobre dividendos', 0, v_isr);
  END IF;
  UPDATE fin.distribution_runs SET journal_entry_id = v_entry WHERE tenant_id = r.tenant_id AND id = r.id;
  RETURN v_entry;
END $$;
