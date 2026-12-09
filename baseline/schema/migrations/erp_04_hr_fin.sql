-- =============================================================================
-- HR – planilla (períodos, líneas por empleado)
-- =============================================================================
CREATE TABLE hr.payroll_runs (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    period_from        date NOT NULL,
    period_to          date NOT NULL,
    pay_date           date,
    frequency          text NOT NULL CHECK (frequency IN ('semanal','quincenal','mensual','extraordinaria','bono14','aguinaldo')),
    status             text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','pending_approval','approved','paid','cancelled')),
    total_gross        core.money,
    total_deductions   core.money,
    total_net          core.money,
    total_employer_cost core.money,
    approval_request_id uuid,
    notes              text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (period_to >= period_from),
    UNIQUE (tenant_id, frequency, period_from, period_to)
);

CREATE TABLE hr.payroll_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    payroll_run_id       uuid NOT NULL,
    employee_id          uuid NOT NULL,
    days_worked          numeric(5,2),
    base_salary          core.money NOT NULL DEFAULT 0,
    extra_shifts         core.money NOT NULL DEFAULT 0,      -- "Extra de turno"
    incentive_bonus      core.money NOT NULL DEFAULT 0,      -- bonificación incentivo
    tips                 core.money NOT NULL DEFAULT 0,
    other_income         core.money NOT NULL DEFAULT 0,
    igss_employee        core.money NOT NULL DEFAULT 0,
    isr_withheld         core.money NOT NULL DEFAULT 0,
    loan_deduction       core.money NOT NULL DEFAULT 0,      -- descuento de préstamo (CxC empleado)
    other_deductions     core.money NOT NULL DEFAULT 0,
    gross_pay            core.money GENERATED ALWAYS AS (base_salary + extra_shifts + incentive_bonus + tips + other_income) STORED,
    net_pay              core.money GENERATED ALWAYS AS (base_salary + extra_shifts + incentive_bonus + tips + other_income
                                                         - igss_employee - isr_withheld - loan_deduction - other_deductions) STORED,
    igss_employer        core.money NOT NULL DEFAULT 0,
    irtra_intecap        core.money NOT NULL DEFAULT 0,
    paid_transaction_id  uuid,                 -- FK diferida a fin.transactions
    bank_movement_id     uuid,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_run_id) REFERENCES hr.payroll_runs (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    UNIQUE (tenant_id, payroll_run_id, employee_id)
);

-- =============================================================================
-- FIN – parte 2: libro de transacciones (reemplaza los "records" de app de finanzas),
-- CxP, CxC, presupuestos, utilidades, conciliaciones, cierres, KPI
-- =============================================================================

-- Cada ingreso/egreso/traslado de dinero. Un traslado entre cajas son 2 filas
-- con el mismo transfer_group_id (como el pairing de app de finanzas).
CREATE TABLE fin.transactions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    money_account_id    uuid NOT NULL,
    txn_date            date NOT NULL,
    business_date       date,                  -- día operativo al que corresponde
    amount              core.money NOT NULL CHECK (amount <> 0),   -- + ingreso, - egreso
    currency            core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate             numeric(12,6),
    amount_gtq          core.money NOT NULL,
    account_id          uuid,                  -- categoría (NULL = pendiente de clasificar)
    business_unit_id    uuid,
    supplier_id         uuid,
    customer_id         uuid,
    employee_id         uuid,
    partner_id          uuid,
    description         text,
    counterparty        text,
    reference           text,
    payment_method_id   uuid,
    transfer_group_id   uuid,
    status              text NOT NULL DEFAULT 'cleared' CHECK (status IN ('pending','cleared','reconciled','void')),
    -- Vínculos de origen (de dónde salió el registro)
    bank_movement_id    uuid,
    shift_closing_id    uuid,
    card_settlement_id  uuid,
    fel_document_id     uuid,
    event_id            uuid,
    payroll_run_id      uuid,
    approval_request_id uuid,
    legacy_wallet_record_id text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, money_account_id) REFERENCES fin.money_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, payment_method_id) REFERENCES core.payment_methods (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id),
    FOREIGN KEY (tenant_id, card_settlement_id) REFERENCES bank.card_settlements (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, event_id) REFERENCES pos.events (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_run_id) REFERENCES hr.payroll_runs (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (currency = 'GTQ' OR fx_rate IS NOT NULL)
);
CREATE INDEX fin_txn_account_date_idx ON fin.transactions (tenant_id, money_account_id, txn_date DESC);
CREATE INDEX fin_txn_category_date_idx ON fin.transactions (tenant_id, account_id, txn_date);
CREATE INDEX fin_txn_unclassified_idx ON fin.transactions (tenant_id, txn_date) WHERE account_id IS NULL AND status <> 'void';
CREATE INDEX fin_txn_transfer_idx ON fin.transactions (tenant_id, transfer_group_id) WHERE transfer_group_id IS NOT NULL;
CREATE UNIQUE INDEX fin_txn_wallet_uq ON fin.transactions (tenant_id, legacy_wallet_record_id) WHERE legacy_wallet_record_id IS NOT NULL;
-- Un movimiento bancario no puede contabilizarse dos veces en la misma cuenta
CREATE UNIQUE INDEX fin_txn_bank_mov_uq ON fin.transactions (tenant_id, bank_movement_id, money_account_id) WHERE bank_movement_id IS NOT NULL AND status <> 'void';

-- Cuentas por pagar (facturas de proveedores pendientes)
CREATE TABLE fin.bills (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    supplier_id       uuid NOT NULL,
    fel_document_id   uuid,
    purchase_id       uuid,
    bill_number       text,
    issue_date        date NOT NULL,
    due_date          date,
    account_id        uuid,
    business_unit_id  uuid,
    total             core.money NOT NULL CHECK (total >= 0),
    amount_paid       core.money NOT NULL DEFAULT 0 CHECK (amount_paid >= 0),
    balance           core.money GENERATED ALWAYS AS (total - amount_paid) STORED,
    status            text NOT NULL DEFAULT 'open' CHECK (status IN ('open','partial','paid','cancelled','disputed')),
    notes             text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, purchase_id) REFERENCES inv.purchases (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    CHECK (due_date IS NULL OR due_date >= issue_date),
    CHECK (amount_paid <= total)
);
CREATE INDEX bills_open_idx ON fin.bills (tenant_id, due_date) WHERE status IN ('open','partial');
CREATE UNIQUE INDEX bills_fel_uq ON fin.bills (tenant_id, fel_document_id) WHERE fel_document_id IS NOT NULL;

CREATE TABLE fin.bill_payments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bill_id          uuid NOT NULL,
    transaction_id   uuid NOT NULL,
    amount           core.money NOT NULL CHECK (amount > 0),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bill_id) REFERENCES fin.bills (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, transaction_id) REFERENCES fin.transactions (tenant_id, id),
    UNIQUE (tenant_id, bill_id, transaction_id)
);

-- Cuentas por cobrar (hoja de cuentas pendientes: Descripción, Categoria
-- (Socios / Planilla / Eventos), Tipo, Status, Monto inicial, Saldo a la fecha,
-- Fecha inicio, Responsable, Acción pendiente, Comentario; pestañas por persona
-- y "CXC EVENTOS": Fecha, Razón, Descripción, Monto, fecha pagado, cuenta pago)
CREATE TABLE fin.receivables (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    counterparty_type  text NOT NULL CHECK (counterparty_type IN ('customer','employee','partner','supplier','other')),
    customer_id        uuid,
    employee_id        uuid,
    partner_id         uuid,
    supplier_id        uuid,
    counterparty_name  text NOT NULL,
    category           text NOT NULL CHECK (category IN ('eventos','planilla','socios','proveedores','patrocinios','otros')),
    receivable_type    text NOT NULL CHECK (receivable_type IN ('prestamo','anticipo','evento','gasto_por_reponer','especial','otro')),
    description        text NOT NULL,
    start_date         date,
    due_date           date,
    original_amount    core.money NOT NULL CHECK (original_amount > 0),
    balance            core.money NOT NULL CHECK (balance >= 0),
    status             text NOT NULL DEFAULT 'open' CHECK (status IN ('open','updated','paid','written_off','in_collection')),
    responsible        text,
    pending_action     text,
    event_id           uuid,
    deduct_from_payroll boolean NOT NULL DEFAULT false,
    installment_amount core.money,
    notes              text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, event_id) REFERENCES pos.events (tenant_id, id),
    CHECK (balance <= original_amount OR receivable_type = 'especial')
);
CREATE INDEX receivables_open_idx ON fin.receivables (tenant_id, category, status) WHERE status NOT IN ('paid','written_off');

CREATE TABLE fin.receivable_movements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    receivable_id     uuid NOT NULL,
    movement_date     date NOT NULL,
    movement_type     text NOT NULL CHECK (movement_type IN ('charge','payment','payroll_deduction','adjustment','write_off')),
    amount            core.money NOT NULL CHECK (amount > 0),
    document_ref      text,
    description       text,
    transaction_id    uuid,
    payroll_line_id   uuid,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, receivable_id) REFERENCES fin.receivables (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_line_id) REFERENCES hr.payroll_lines (tenant_id, id)
);

-- Presupuestos y metas (hoy solo existe la fila "Meta" de UTILIDAD MENSUAL COCINA)
CREATE TABLE fin.budgets (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    period_month      date NOT NULL CHECK (period_month = date_trunc('month', period_month)::date),
    business_unit_id  uuid,
    account_id        uuid,
    pl_group          text,
    kind              text NOT NULL DEFAULT 'budget' CHECK (kind IN ('budget','goal','forecast')),
    amount            core.money NOT NULL,
    notes             text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    CHECK (account_id IS NOT NULL OR pl_group IS NOT NULL)
);
CREATE UNIQUE INDEX budgets_uq ON fin.budgets (tenant_id, period_month, kind,
    COALESCE(business_unit_id, '00000000-0000-0000-0000-000000000000'::uuid),
    COALESCE(account_id, '00000000-0000-0000-0000-000000000000'::uuid),
    COALESCE(pl_group, ''));

-- Distribución de utilidades a socios
CREATE TABLE fin.profit_distributions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    period_from          date NOT NULL,
    period_to            date NOT NULL,
    net_profit           core.money NOT NULL,
    distributable_pct    numeric(6,3) NOT NULL CHECK (distributable_pct BETWEEN 0 AND 100),
    distributable_amount core.money NOT NULL,
    partner_id           uuid NOT NULL,
    partner_amount       core.money NOT NULL,
    paid_amount          core.money NOT NULL DEFAULT 0,
    status               text NOT NULL DEFAULT 'calculated' CHECK (status IN ('calculated','approved','partially_paid','paid')),
    approval_request_id  uuid,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, partner_id) REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (period_to >= period_from),
    UNIQUE (tenant_id, period_from, period_to, partner_id)
);

-- Cierre contable mensual (meta: antes del día 10)
CREATE TABLE fin.period_closes (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    period_month    date NOT NULL CHECK (period_month = date_trunc('month', period_month)::date),
    status          text NOT NULL DEFAULT 'open' CHECK (status IN ('open','in_progress','closed','reopened')),
    checklist       jsonb NOT NULL DEFAULT '{}'::jsonb,
    closed_at       timestamptz,
    closed_by       text,
    notes           text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, period_month)
);

-- Conciliaciones (caja-banco, tarjeta-banco, DTE-venta, banco-libros, app de finanzas-legacy)
CREATE TABLE fin.reconciliations (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    recon_type      text NOT NULL CHECK (recon_type IN ('cash_bank','card_bank','fel_sales','bank_books','pos_reported','legacy_wallet')),
    period_from     date NOT NULL,
    period_to       date NOT NULL,
    bank_account_id uuid,
    expected_total  core.money,
    actual_total    core.money,
    difference      core.money GENERATED ALWAYS AS (actual_total - expected_total) STORED,
    status          text NOT NULL DEFAULT 'open' CHECK (status IN ('open','pending_approval','approved','closed')),
    approved_by     text,
    approved_at     timestamptz,
    report_md       text,                      -- ej. reporte del cruce con el banco
    process_version text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    CHECK (period_to >= period_from)
);

CREATE TABLE fin.reconciliation_items (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    reconciliation_id  uuid NOT NULL,
    left_table         text NOT NULL,          -- 'pos.card_batches'
    left_id            uuid,
    right_table        text,                   -- 'bank.card_settlements'
    right_id           uuid,
    left_amount        core.money,
    right_amount       core.money,
    difference         core.money GENERATED ALWAYS AS (COALESCE(right_amount,0) - COALESCE(left_amount,0)) STORED,
    match_status       text NOT NULL CHECK (match_status IN ('matched','partial','unmatched_left','unmatched_right','manual')),
    note               text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, reconciliation_id) REFERENCES fin.reconciliations (tenant_id, id) ON DELETE CASCADE
);

-- Scorecard semanal de KPI para líderes (máx. 3 por líder)
CREATE TABLE fin.kpi_definitions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code            text NOT NULL,
    name            text NOT NULL,
    owner_employee_id uuid,
    unit            text NOT NULL DEFAULT 'GTQ' CHECK (unit IN ('GTQ','pct','count','minutes','ratio')),
    frequency       text NOT NULL DEFAULT 'weekly' CHECK (frequency IN ('daily','weekly','monthly')),
    direction       text NOT NULL DEFAULT 'higher_better' CHECK (direction IN ('higher_better','lower_better','target')),
    target_value    numeric(16,4),
    formula_sql     text,                      -- vista/consulta que lo calcula
    is_active       boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, owner_employee_id) REFERENCES hr.employees (tenant_id, id),
    UNIQUE (tenant_id, code)
);

CREATE TABLE fin.kpi_values (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    kpi_id          uuid NOT NULL,
    period_start    date NOT NULL,
    period_end      date NOT NULL,
    value           numeric(16,4),
    status          text NOT NULL DEFAULT 'ok' CHECK (status IN ('ok','missing','partial')),
    process_version text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, kpi_id) REFERENCES fin.kpi_definitions (tenant_id, id) ON DELETE CASCADE,
    UNIQUE (tenant_id, kpi_id, period_start),
    CHECK (period_end >= period_start)
);

-- =============================================================================
-- LLAVES FORÁNEAS DIFERIDAS (resuelven dependencias circulares entre módulos)
-- =============================================================================
ALTER TABLE platform.app_users   ADD FOREIGN KEY (tenant_id, employee_id)       REFERENCES hr.employees (tenant_id, id);
ALTER TABLE core.suppliers       ADD FOREIGN KEY (tenant_id, default_account_id) REFERENCES fin.accounts (tenant_id, id);
ALTER TABLE core.payment_methods ADD FOREIGN KEY (tenant_id, money_account_id)  REFERENCES fin.money_accounts (tenant_id, id);
ALTER TABLE pos.sales            ADD FOREIGN KEY (tenant_id, fel_document_id)   REFERENCES fel.documents (tenant_id, id);
ALTER TABLE pos.events           ADD FOREIGN KEY (tenant_id, money_account_id)  REFERENCES fin.money_accounts (tenant_id, id);
ALTER TABLE pos.events           ADD FOREIGN KEY (tenant_id, fel_document_id)   REFERENCES fel.documents (tenant_id, id);
ALTER TABLE pos.cash_deposits    ADD FOREIGN KEY (tenant_id, from_money_account_id) REFERENCES fin.money_accounts (tenant_id, id);
ALTER TABLE pos.tip_allocations  ADD FOREIGN KEY (tenant_id, paid_transaction_id) REFERENCES fin.transactions (tenant_id, id);
ALTER TABLE hr.payroll_lines     ADD FOREIGN KEY (tenant_id, paid_transaction_id) REFERENCES fin.transactions (tenant_id, id);
