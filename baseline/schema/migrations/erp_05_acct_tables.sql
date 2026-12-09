-- =============================================================================
-- MÓDULO ACCT (v2.0) – CONTABILIDAD FORMAL Y CUMPLIMIENTO GUATEMALA
-- Partida doble (Libro Diario / Mayor), ejercicios y periodos, reglas de
-- contabilización automática desde los módulos operativos, activos fijos y
-- depreciación (Decreto 10-2012), perfil fiscal y declaraciones SAT, y
-- provisiones laborales (aguinaldo, Bono 14, vacaciones, indemnización).
--
-- Relación con FIN: fin.accounts sigue siendo el catálogo único de cuentas
-- (ahora con naturaleza y bandera de cuenta de detalle); fin.transactions sigue
-- siendo el libro de caja (reemplazo de app de finanzas). ACCT es el libro legal: cada
-- póliza apunta a su documento operativo de origen.
-- Las tasas legales son parámetros por negocio (acct.statutory_rates) y deben
-- validarse con el contador antes de producción.
-- =============================================================================

-- Integraciones con tablas existentes --------------------------------------
-- Cuenta contable de cada caja/banco (para que las reglas sepan a qué cuenta va el dinero)
ALTER TABLE fin.money_accounts ADD COLUMN ledger_account_id uuid;
ALTER TABLE fin.money_accounts ADD FOREIGN KEY (tenant_id, ledger_account_id) REFERENCES fin.accounts (tenant_id, id);

-- Tasas legales y parámetros (IVA, ISO, ISR, IGSS, prestaciones, depreciación)
CREATE TABLE acct.statutory_rates (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    rate_code        text NOT NULL,          -- 'iva_general','prov_aguinaldo','dep_equipo_computo'...
    category         text NOT NULL CHECK (category IN ('tax','payroll','labor_provision','depreciation','other')),
    rate_pct         numeric(7,4) NOT NULL CHECK (rate_pct >= 0 AND rate_pct <= 100),
    threshold_amount core.money,             -- p. ej. tramo de Q30,000 del ISR simplificado
    valid_from       date NOT NULL,
    valid_to         date,
    legal_basis      text,                   -- 'Decreto 10-2012 art. 28'
    notes            text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, rate_code, valid_from),
    CHECK (valid_to IS NULL OR valid_to >= valid_from)
);

-- Ejercicios fiscales (en Guatemala el periodo de liquidación del ISR es 1 ene – 31 dic)
CREATE TABLE acct.fiscal_years (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    year_code        text NOT NULL,          -- '2026'
    start_date       date NOT NULL,
    end_date         date NOT NULL,
    status           text NOT NULL DEFAULT 'open' CHECK (status IN ('open','closing','closed','locked')),
    retained_earnings_account_id uuid,       -- cuenta de utilidades acumuladas para la póliza de cierre
    closing_entry_id uuid,                   -- FK diferida a acct.journal_entries
    opening_entry_id uuid,
    closed_at        timestamptz,
    closed_by        text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, year_code),
    FOREIGN KEY (tenant_id, retained_earnings_account_id) REFERENCES fin.accounts (tenant_id, id),
    CHECK (end_date > start_date),
    EXCLUDE USING gist (tenant_id WITH =, daterange(start_date, end_date, '[]') WITH &&)
);

-- Periodos mensuales. open = se contabiliza; closing = solo ajustes/cierre;
-- closed = no admite pólizas (se puede reabrir); locked = definitivo (declarado).
CREATE TABLE acct.fiscal_periods (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fiscal_year_id   uuid NOT NULL,
    period_no        smallint NOT NULL CHECK (period_no BETWEEN 1 AND 12),
    start_date       date NOT NULL,
    end_date         date NOT NULL,
    status           text NOT NULL DEFAULT 'open' CHECK (status IN ('open','closing','closed','locked')),
    fin_period_close_id uuid,                -- checklist operativo de fin.period_closes
    closed_at        timestamptz,
    closed_by        text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fiscal_year_id) REFERENCES acct.fiscal_years (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_period_close_id) REFERENCES fin.period_closes (tenant_id, id),
    UNIQUE (tenant_id, fiscal_year_id, period_no),
    CHECK (end_date >= start_date),
    CHECK (status NOT IN ('closed','locked') OR closed_at IS NOT NULL),
    EXCLUDE USING gist (tenant_id WITH =, daterange(start_date, end_date, '[]') WITH &&)
);

-- Reglas de contabilización automática (versionadas por negocio)
CREATE TABLE acct.posting_rules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    rule_code        text NOT NULL,          -- 'fel_emitida_contado'
    version          core.semver NOT NULL DEFAULT 'v1.0',
    event_type       text NOT NULL CHECK (event_type IN (
                       'pos_shift_closing','pos_card_settlement','fel_issued','fel_received',
                       'bank_movement','purchase','inventory_consumption','cost_of_sales',
                       'payroll','labor_provision','labor_provision_payment','depreciation',
                       'fixed_asset_acquisition','tax_filing','tax_payment','petty_cash_replenishment','petty_cash_count_adjustment','partner_capital_contribution','partner_capital_withdrawal','partner_loan','profit_distribution','dividend_payment','crm_customer_advance','crm_revenue_recognition','crm_engagement_expense','crm_staff_payout','manual_template')),
    entry_type       text NOT NULL CHECK (entry_type IN ('diario','ingreso','egreso','ajuste','cierre','apertura','planilla','depreciacion','costo_venta','reversion')),
    description      text NOT NULL,
    conditions       jsonb NOT NULL DEFAULT '{}'::jsonb,   -- filtros: {"dte_type":["FACT"],"business_unit":"BAR"}
    priority         integer NOT NULL DEFAULT 100,
    process_key      text,                   -- procedimiento del catálogo que la usa
    status           text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','retired')),
    valid_from       date NOT NULL DEFAULT CURRENT_DATE,
    valid_to         date,
    approved_by      text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, rule_code, version),
    CHECK (valid_to IS NULL OR valid_to >= valid_from)
);
CREATE INDEX posting_rules_event_idx ON acct.posting_rules (tenant_id, event_type, status, priority);

CREATE TABLE acct.posting_rule_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    posting_rule_id  uuid NOT NULL,
    line_no          smallint NOT NULL,
    side             text NOT NULL CHECK (side IN ('debit','credit')),
    account_id       uuid,                   -- cuenta fija...
    account_resolver text,                   -- ...o resuelta en tiempo de ejecución: 'money_account','supplier','bank'...
    amount_source    text NOT NULL,          -- clave del evento: 'total','net_amount','vat_amount','commission_amount' o '__balance__'
    amount_factor    numeric(9,6) NOT NULL DEFAULT 1 CHECK (amount_factor > 0),
    use_source_business_unit boolean NOT NULL DEFAULT true,
    description_template text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, posting_rule_id) REFERENCES acct.posting_rules (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    UNIQUE (tenant_id, posting_rule_id, line_no),
    CHECK (account_id IS NOT NULL OR account_resolver IS NOT NULL)
);

-- Pólizas (asientos). Se crean en 'draft'; acct.post_entry() las contabiliza
-- validando partida doble y periodo; nunca se editan después: se reversan.
CREATE TABLE acct.journal_entries (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fiscal_period_id   uuid NOT NULL,        -- si se omite, el trigger lo resuelve con entry_date
    entry_type         text NOT NULL CHECK (entry_type IN ('diario','ingreso','egreso','ajuste','cierre','apertura','planilla','depreciacion','costo_venta','reversion')),
    entry_number       integer,              -- correlativo por periodo y tipo, asignado al contabilizar
    entry_date         date NOT NULL,
    description        text NOT NULL,
    currency           core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate            numeric(12,6) NOT NULL DEFAULT 1 CHECK (fx_rate > 0),
    status             text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','posted','reversed')),
    total_debit_gtq    core.money,
    total_credit_gtq   core.money,
    posted_at          timestamptz,
    posted_by          text,
    reverses_entry_id  uuid,                 -- esta póliza reversa a otra
    reversed_by_entry_id uuid,               -- (en la original) póliza que la reversó
    reversed_at        timestamptz,
    -- Trazabilidad al documento operativo de origen
    source_table       text,                 -- 'fel.documents','pos.shift_closings'...
    source_id          uuid,
    posting_rule_id    uuid,
    fin_transaction_id uuid,
    fel_document_id    uuid,
    shift_closing_id   uuid,
    card_settlement_id uuid,
    bank_movement_id   uuid,
    payroll_run_id     uuid,
    inv_count_id       uuid,                 -- conteo físico (inv.counts) para costo de venta
    approval_request_id uuid,                -- obligatoria si un agente contabiliza un ajuste manual
    process_version    text,                 -- 'contabilidad.fel_emitida@v1.0'
    attachment_id      uuid,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fiscal_period_id)   REFERENCES acct.fiscal_periods (tenant_id, id),
    FOREIGN KEY (tenant_id, reverses_entry_id)  REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, reversed_by_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, posting_rule_id)    REFERENCES acct.posting_rules (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id)    REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id)   REFERENCES pos.shift_closings (tenant_id, id),
    FOREIGN KEY (tenant_id, card_settlement_id) REFERENCES bank.card_settlements (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id)   REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_run_id)     REFERENCES hr.payroll_runs (tenant_id, id),
    FOREIGN KEY (tenant_id, inv_count_id)       REFERENCES inv.counts (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)      REFERENCES core.attachments (tenant_id, id),
    UNIQUE (tenant_id, fiscal_period_id, entry_type, entry_number),
    CHECK ((source_table IS NULL) = (source_id IS NULL)),
    CHECK (source_table IS NULL OR source_table ~ '^[a-z_]+\.[a-z_]+$'),
    CHECK (currency <> 'GTQ' OR fx_rate = 1),
    CHECK ((status = 'draft') = (entry_number IS NULL)),
    CHECK (status = 'draft' OR (posted_at IS NOT NULL AND total_debit_gtq = total_credit_gtq)),
    CHECK ((entry_type = 'reversion') = (reverses_entry_id IS NOT NULL)),
    CHECK (reverses_entry_id IS NULL OR reverses_entry_id <> id)
);
CREATE INDEX je_period_idx  ON acct.journal_entries (tenant_id, fiscal_period_id, status);
CREATE INDEX je_date_idx    ON acct.journal_entries (tenant_id, entry_date);
CREATE INDEX je_source_idx  ON acct.journal_entries (tenant_id, source_table, source_id);
-- Idempotencia contable: un documento de origen no se contabiliza dos veces con el mismo tipo
-- (si se reversa, la original queda 'reversed' y se puede volver a contabilizar).
CREATE UNIQUE INDEX je_source_once_uq ON acct.journal_entries (tenant_id, source_table, source_id, entry_type)
  WHERE source_id IS NOT NULL AND reverses_entry_id IS NULL AND status IN ('draft','posted');
CREATE UNIQUE INDEX je_reversed_once_uq ON acct.journal_entries (tenant_id, reverses_entry_id)
  WHERE reverses_entry_id IS NOT NULL;

ALTER TABLE acct.fiscal_years ADD FOREIGN KEY (tenant_id, closing_entry_id) REFERENCES acct.journal_entries (tenant_id, id);
ALTER TABLE acct.fiscal_years ADD FOREIGN KEY (tenant_id, opening_entry_id) REFERENCES acct.journal_entries (tenant_id, id);

-- Líneas de póliza (Debe / Haber) en moneda de la póliza y en GTQ
CREATE TABLE acct.journal_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    journal_entry_id uuid NOT NULL,
    line_no          smallint NOT NULL CHECK (line_no > 0),
    account_id       uuid NOT NULL,
    description      text,
    debit            numeric(16,2) NOT NULL DEFAULT 0 CHECK (debit >= 0),
    credit           numeric(16,2) NOT NULL DEFAULT 0 CHECK (credit >= 0),
    debit_gtq        numeric(16,2) NOT NULL CHECK (debit_gtq >= 0),     -- si se omite, lo calcula el trigger
    credit_gtq       numeric(16,2) NOT NULL CHECK (credit_gtq >= 0),
    business_unit_id uuid,                   -- centro de costo
    supplier_id      uuid,
    customer_id      uuid,
    employee_id      uuid,
    partner_id       uuid,
    fel_document_id  uuid,                   -- documento por línea (libros de compras/ventas)
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, account_id)       REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id)      REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id)      REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)      REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, partner_id)       REFERENCES fin.partners (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id)  REFERENCES fel.documents (tenant_id, id),
    UNIQUE (tenant_id, journal_entry_id, line_no),
    CHECK ((debit = 0) <> (credit = 0)),                     -- una línea es Debe o Haber, nunca ambos ni cero
    CHECK ((debit_gtq = 0) <> (credit_gtq = 0)),
    CHECK ((debit > 0) = (debit_gtq > 0))
);
CREATE INDEX jl_account_idx ON acct.journal_lines (tenant_id, account_id);
CREATE INDEX jl_entry_idx   ON acct.journal_lines (tenant_id, journal_entry_id);

-- Correlativos de pólizas por periodo y tipo (sin huecos: se asignan al contabilizar)
CREATE TABLE acct.entry_sequences (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fiscal_period_id uuid NOT NULL,
    entry_type       text NOT NULL,
    last_number      integer NOT NULL DEFAULT 0 CHECK (last_number >= 0),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fiscal_period_id) REFERENCES acct.fiscal_periods (tenant_id, id),
    UNIQUE (tenant_id, fiscal_period_id, entry_type)
);

-- Saldos por cuenta y periodo (foto al cerrar; las vistas calculan en vivo)
CREATE TABLE acct.account_balances (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fiscal_period_id uuid NOT NULL,
    account_id       uuid NOT NULL,
    opening_balance  numeric(16,2) NOT NULL DEFAULT 0,   -- con el signo de la naturaleza de la cuenta
    period_debit     numeric(16,2) NOT NULL DEFAULT 0,
    period_credit    numeric(16,2) NOT NULL DEFAULT 0,
    closing_balance  numeric(16,2) NOT NULL DEFAULT 0,
    computed_at      timestamptz NOT NULL DEFAULT now(),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fiscal_period_id) REFERENCES acct.fiscal_periods (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, account_id)       REFERENCES fin.accounts (tenant_id, id),
    UNIQUE (tenant_id, fiscal_period_id, account_id)
);

-- Activos fijos (mobiliario, equipo de cocina y bar, cómputo, vehículos, mejoras en local)
CREATE TABLE acct.fixed_assets (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    asset_code         text NOT NULL,
    name               text NOT NULL,
    asset_class        text NOT NULL CHECK (asset_class IN ('mobiliario_equipo','equipo_cocina_bar','equipo_computo','vehiculos',
                                                            'edificios','mejoras_local_arrendado','herramientas','gastos_organizacion','otros')),
    branch_id          uuid,
    business_unit_id   uuid,
    location_note      text,
    serial_number      text,
    acquisition_date   date NOT NULL,
    in_service_date    date NOT NULL,
    historical_cost    core.money NOT NULL CHECK (historical_cost > 0),
    residual_value     core.money NOT NULL DEFAULT 0 CHECK (residual_value >= 0),
    depreciation_method text NOT NULL DEFAULT 'straight_line' CHECK (depreciation_method IN ('straight_line')),
    annual_rate_pct    numeric(7,4) NOT NULL CHECK (annual_rate_pct > 0 AND annual_rate_pct <= 100),  -- si se omite: tasa legal de la clase
    useful_life_months integer CHECK (useful_life_months IS NULL OR useful_life_months > 0),
    asset_account_id   uuid NOT NULL,
    accumulated_dep_account_id uuid NOT NULL,
    expense_account_id uuid NOT NULL,
    accumulated_depreciation core.money NOT NULL DEFAULT 0 CHECK (accumulated_depreciation >= 0),
    net_book_value     core.money GENERATED ALWAYS AS (historical_cost - accumulated_depreciation) STORED,
    supplier_id        uuid,
    fel_document_id    uuid,                 -- factura de compra
    acquisition_entry_id uuid,
    status             text NOT NULL DEFAULT 'active' CHECK (status IN ('active','disposed','fully_depreciated')),
    disposal_date      date,
    disposal_amount    core.money,
    disposal_entry_id  uuid,
    attachment_id      uuid,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, asset_code),
    FOREIGN KEY (tenant_id, branch_id)        REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, asset_account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, accumulated_dep_account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, expense_account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id)      REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id)  REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, acquisition_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, disposal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)    REFERENCES core.attachments (tenant_id, id),
    CHECK (residual_value < historical_cost),
    CHECK (accumulated_depreciation <= historical_cost - residual_value),
    CHECK (in_service_date >= acquisition_date),
    CHECK (status <> 'disposed' OR disposal_date IS NOT NULL),
    CHECK (asset_account_id <> accumulated_dep_account_id AND asset_account_id <> expense_account_id)
);

-- Corridas mensuales de depreciación por activo
CREATE TABLE acct.depreciation_schedules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    fixed_asset_id     uuid NOT NULL,
    fiscal_period_id   uuid NOT NULL,
    period_month       date NOT NULL CHECK (period_month = date_trunc('month', period_month)::date),
    depreciation_amount core.money NOT NULL CHECK (depreciation_amount > 0),
    accumulated_after  core.money NOT NULL,
    net_book_value_after core.money NOT NULL CHECK (net_book_value_after >= 0),
    journal_entry_id   uuid,
    status             text NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','posted','cancelled')),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, fixed_asset_id)   REFERENCES acct.fixed_assets (tenant_id, id),
    FOREIGN KEY (tenant_id, fiscal_period_id) REFERENCES acct.fiscal_periods (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    UNIQUE (tenant_id, fixed_asset_id, period_month),
    CHECK (status <> 'posted' OR journal_entry_id IS NOT NULL)
);

-- Perfil fiscal del negocio (vigencias sin traslape)
CREATE TABLE acct.tax_profiles (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    legal_name           text NOT NULL,
    nit                  core.nit NOT NULL,
    vat_regime           text NOT NULL CHECK (vat_regime IN ('iva_general','pequeno_contribuyente')),
    isr_regime           text CHECK (isr_regime IN ('isr_sobre_utilidades','isr_opcional_simplificado')),
    iso_applies          boolean NOT NULL DEFAULT false,   -- ISO solo aplica con ISR sobre utilidades
    is_vat_withholding_agent boolean NOT NULL DEFAULT false,
    is_isr_withholding_agent boolean NOT NULL DEFAULT false,
    is_special_taxpayer  boolean NOT NULL DEFAULT false,    -- contribuyente especial
    igss_patronal_number text,
    fel_certifier        text,
    valid_from           date NOT NULL,
    valid_to             date,
    notes                text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    CHECK (valid_to IS NULL OR valid_to >= valid_from),
    CHECK (vat_regime = 'pequeno_contribuyente' OR isr_regime IS NOT NULL),
    CHECK (NOT iso_applies OR isr_regime = 'isr_sobre_utilidades'),
    EXCLUDE USING gist (tenant_id WITH =, daterange(valid_from, COALESCE(valid_to, 'infinity'::date), '[]') WITH &&)
);

-- Declaraciones SAT / IGSS
CREATE TABLE acct.tax_filings (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    tax_profile_id     uuid,
    tax_type           text NOT NULL CHECK (tax_type IN ('IVA','IVA_PEQUENO','ISR_MENSUAL','ISR_TRIMESTRAL','ISR_ANUAL','ISO',
                                                         'RETENCION_IVA','RETENCION_ISR','IGSS_PLANILLA')),
    period_kind        text NOT NULL CHECK (period_kind IN ('mensual','trimestral','anual')),
    period_start       date NOT NULL,
    period_end         date NOT NULL,
    form_code          text,                 -- 'SAT-2237' (IVA general), 'SAT-1311', 'SAT-1411'...
    form_number        text,                 -- número de formulario
    access_number      text,                 -- número de acceso / boleta
    taxable_base       core.money NOT NULL DEFAULT 0,
    debit_fiscal       core.money NOT NULL DEFAULT 0,   -- IVA débito
    credit_fiscal      core.money NOT NULL DEFAULT 0,   -- IVA crédito
    credit_carryforward_prev core.money NOT NULL DEFAULT 0,   -- remanente del periodo anterior
    withholdings_creditable  core.money NOT NULL DEFAULT 0,   -- retenciones/ISO acreditables
    tax_amount         core.money NOT NULL DEFAULT 0,   -- impuesto determinado
    penalties_interest core.money NOT NULL DEFAULT 0 CHECK (penalties_interest >= 0),
    amount_payable     core.money NOT NULL DEFAULT 0 CHECK (amount_payable >= 0),
    credit_carryforward_next core.money NOT NULL DEFAULT 0 CHECK (credit_carryforward_next >= 0),
    due_date           date,
    status             text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','filed','paid','rectified')),
    filed_at           timestamptz,
    paid_at            timestamptz,
    rectifies_filing_id uuid,
    bank_movement_id   uuid,
    fin_transaction_id uuid,
    journal_entry_id   uuid,
    attachment_id      uuid,                 -- PDF del formulario en core.attachments
    receipt_attachment_id uuid,              -- constancia de pago
    approval_request_id uuid,
    prepared_by        text,
    process_version    text,
    notes              text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, tax_profile_id)   REFERENCES acct.tax_profiles (tenant_id, id),
    FOREIGN KEY (tenant_id, rectifies_filing_id) REFERENCES acct.tax_filings (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id)    REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, receipt_attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (period_end >= period_start),
    CHECK (form_code IS NULL OR form_code ~ '^(SAT-[0-9]{3,5}|IGSS-[A-Z0-9-]+|[A-Z]{2,}[A-Z0-9-]*)$'),
    CHECK (status NOT IN ('filed','paid') OR (filed_at IS NOT NULL AND form_number IS NOT NULL)),
    CHECK (status <> 'paid' OR paid_at IS NOT NULL OR amount_payable = 0),
    CHECK (NOT (amount_payable > 0 AND credit_carryforward_next > 0))
);
CREATE UNIQUE INDEX tax_filings_period_uq ON acct.tax_filings (tenant_id, tax_type, period_start, period_end)
  WHERE status <> 'rectified' AND rectifies_filing_id IS NULL;
CREATE INDEX tax_filings_due_idx ON acct.tax_filings (tenant_id, due_date) WHERE status = 'draft';

-- Provisiones laborales Guatemala (aguinaldo, Bono 14, vacaciones, indemnización)
CREATE TABLE acct.labor_provisions (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id        uuid NOT NULL,
    payroll_run_id     uuid,
    period_month       date NOT NULL CHECK (period_month = date_trunc('month', period_month)::date),
    provision_type     text NOT NULL CHECK (provision_type IN ('aguinaldo','bono14','vacaciones','indemnizacion')),
    movement_type      text NOT NULL CHECK (movement_type IN ('accrual','payment','adjustment')),
    base_amount        core.money,           -- salario ordinario + extraordinario del periodo
    rate_pct           numeric(7,4) CHECK (rate_pct IS NULL OR (rate_pct > 0 AND rate_pct <= 100)),
    amount             core.money NOT NULL CHECK (amount <> 0),
    signed_amount      core.money GENERATED ALWAYS AS (CASE WHEN movement_type = 'payment' THEN -amount ELSE amount END) STORED,
    journal_entry_id   uuid,
    fin_transaction_id uuid,                 -- pago efectivo de la prestación
    status             text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','posted','cancelled')),
    notes              text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id)      REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_run_id)   REFERENCES hr.payroll_runs (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    CHECK (movement_type = 'adjustment' OR amount > 0),
    CHECK (movement_type <> 'accrual' OR (base_amount IS NOT NULL AND rate_pct IS NOT NULL)),
    CHECK (status <> 'posted' OR journal_entry_id IS NOT NULL)
);
CREATE UNIQUE INDEX labor_prov_accrual_uq ON acct.labor_provisions (tenant_id, employee_id, provision_type, period_month, payroll_run_id)
  NULLS NOT DISTINCT WHERE movement_type = 'accrual' AND status <> 'cancelled';
CREATE INDEX labor_prov_emp_idx ON acct.labor_provisions (tenant_id, employee_id, provision_type);
