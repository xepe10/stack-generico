-- =============================================================================
-- MÓDULO CORE (datos maestros compartidos por todos los módulos)
-- =============================================================================

-- Unidades de negocio / centros de costo. Ej.: Bar, Cocina, Eventos,
-- Taller (p. ej. de hielo), Merch/Tienda, Capacitaciones (ver categorías de la app de finanzas
-- y las pestañas de utilidad por unidad).
CREATE TABLE core.business_units (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code        text NOT NULL,
    name        text NOT NULL,
    unit_type   text NOT NULL DEFAULT 'operation' CHECK (unit_type IN ('operation','kitchen','events','side_business','retail','admin')),
    is_active   boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code)
);

-- Tipo de cambio (Registro de cierres tiene "Cambio $" y "Efectivo $")
CREATE TABLE core.fx_rates (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    rate_date      date NOT NULL,
    from_currency  core.currency_code NOT NULL,
    to_currency    core.currency_code NOT NULL DEFAULT 'GTQ',
    rate           numeric(12,6) NOT NULL CHECK (rate > 0),
    rate_type      text NOT NULL DEFAULT 'house' CHECK (rate_type IN ('house','banguat','bank')),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, rate_date, from_currency, to_currency, rate_type),
    CHECK (from_currency <> to_currency)
);

-- Evidencias: fotos de corte, slips de terminal, XLS banco, XML DTE (RF-04)
CREATE TABLE core.attachments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    entity_schema  text,
    entity_table   text,
    entity_id      uuid,
    kind           text NOT NULL CHECK (kind IN ('closing_photo','terminal_slip','pos_report','bank_statement','dte_xml','dte_pdf','receipt','contract','tax_filing','tax_receipt','asset_document','petty_cash_voucher','petty_cash_count','partner_capital_deed','partner_loan_agreement','shareholder_minutes','employee_document','employment_contract','termination_letter','igss_certificate','disciplinary_act','job_description','performance_review','quote_pdf','sales_contract','other')),
    storage_uri    text NOT NULL,
    mime_type      text,
    sha256         text CHECK (sha256 ~ '^[0-9a-f]{64}$'),
    captured_at    timestamptz,
    whatsapp_message_id text,
    description    text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id)
);
CREATE INDEX attachments_entity_idx ON core.attachments (tenant_id, entity_table, entity_id);
CREATE UNIQUE INDEX attachments_sha_uq ON core.attachments (tenant_id, sha256) WHERE sha256 IS NOT NULL;

-- Proveedores (hoy viven como subcategorías de app de finanzas: Licores > <marca>,
-- Insumos > <proveedor>..., y como emisores en "Recibidos" de FEL)
CREATE TABLE core.suppliers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    name                 text NOT NULL,
    legal_name           text,
    nit                  core.nit,
    supplier_type        text NOT NULL DEFAULT 'goods' CHECK (supplier_type IN ('liquor','food_supplies','services','utilities','rent','government','payroll_related','other','goods')),
    contact_name         text,
    phone                text,
    email                text,
    payment_terms_days   integer NOT NULL DEFAULT 0 CHECK (payment_terms_days >= 0),
    default_account_id   uuid,                 -- FK diferida a fin.accounts
    inventory_supplier_ref text,                -- id del proveedor en el maestro del sistema de inventario
    is_active            boolean NOT NULL DEFAULT true,
    notes                text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id)
);
CREATE UNIQUE INDEX suppliers_tenant_nit_uq ON core.suppliers (tenant_id, nit) WHERE nit IS NOT NULL AND nit <> 'CF';
CREATE INDEX suppliers_name_idx ON core.suppliers (tenant_id, lower(name));

-- Clientes (facturación con NIT, eventos privados, cuentas por cobrar)
CREATE TABLE core.customers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    name           text NOT NULL,
    nit            core.nit,
    customer_type  text NOT NULL DEFAULT 'consumer' CHECK (customer_type IN ('consumer','corporate','event','sponsor','partner','employee')),
    contact_name   text,
    phone          text,
    email          text,
    is_active      boolean NOT NULL DEFAULT true,
    notes          text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id)
);
CREATE UNIQUE INDEX customers_tenant_nit_uq ON core.customers (tenant_id, nit) WHERE nit IS NOT NULL AND nit <> 'CF';

-- Métodos de pago típicos: Efectivo Q, Efectivo $, Tarjeta, Bitcoin,
-- transferencia, cortesía.
CREATE TABLE core.payment_methods (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code              text NOT NULL,           -- 'cash_gtq','cash_usd','card','bitcoin','transfer','courtesy'
    name              text NOT NULL,
    kind              text NOT NULL CHECK (kind IN ('cash','card','transfer','crypto','courtesy','voucher','other')),
    currency          core.currency_code NOT NULL DEFAULT 'GTQ',
    processor         text,                    -- 'banco'
    fee_pct           numeric(6,4) CHECK (fee_pct IS NULL OR (fee_pct >= 0 AND fee_pct < 1)),
    money_account_id  uuid,                    -- FK diferida a fin.money_accounts (a dónde cae)
    pos_method_name   text,                    -- nombre en POS ('Efectivo','Tarjeta','Dolares')
    is_active         boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code)
);

-- =============================================================================
-- MÓDULO HR (empleados, horarios, asistencia; planilla al final)
-- =============================================================================
-- Hoy los empleados aparecen como columnas en "Registro de cierres"/"Propinas",
-- como subcategorías app de finanzas (sueldos > <nombre>) y en DataBiometrico.
CREATE TABLE hr.employees (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id          uuid,
    business_unit_id   uuid,
    full_name          text NOT NULL,
    alias              text,                   -- nombre corto usado en hojas ('Chepe','Mateo')
    role_title         text,                   -- bartender, mesero, host, chef, admin...
    department         text CHECK (department IN ('servicio','barra','cocina','limpieza','admin','hielo','eventos','seguridad','otro')),
    tip_group          text CHECK (tip_group IN ('servicio','limpieza','admin','none')),
    phone_whatsapp     text,
    email              text,
    national_id_last4  text CHECK (national_id_last4 ~ '^[0-9]{4}$'),  -- DPI enmascarado
    igss_affiliation   text,
    nit                core.nit,
    hire_date          date,
    termination_date   date,
    employment_type    text NOT NULL DEFAULT 'planilla' CHECK (employment_type IN ('planilla','por_turno','servicios_profesionales','temporal')),
    base_salary        core.money CHECK (base_salary IS NULL OR base_salary >= 0),
    pay_frequency      text CHECK (pay_frequency IN ('semanal','quincenal','mensual','por_turno','por_hora')),
    biometric_code     text,                   -- ID en el reloj biométrico
    bank_account_masked text,
    is_active          boolean NOT NULL DEFAULT true,   -- lo mantiene la base: false cuando employee_status = 'terminated'
    -- v2.3: expediente completo del colaborador
    document_type      text NOT NULL DEFAULT 'DPI' CHECK (document_type IN ('DPI','pasaporte','otro')),
    document_number    text,                   -- DPI completo (13 dígitos, CUI); dato sensible: solo módulo hr
    irtra_affiliation  text,
    birth_date         date,
    gender             text CHECK (gender IN ('F','M','X')),
    address_line       text,
    address_municipality text,
    address_department text,                   -- departamento geográfico de Guatemala
    emergency_contact_name  text,
    emergency_contact_phone text,
    emergency_contact_relationship text,
    payroll_bank_name  text,
    payroll_bank_account_type text CHECK (payroll_bank_account_type IN ('monetaria','ahorro')),
    payroll_bank_account_number text,          -- cuenta para depósito de nómina; dato sensible: solo módulo hr
    department_id      uuid,                   -- FK a hr.departments (se agrega en 39h_hr_people.sql)
    position_id        uuid,                   -- FK a hr.job_positions
    manager_employee_id uuid,                  -- jefe inmediato
    contract_type      text NOT NULL DEFAULT 'indefinido'
                       CHECK (contract_type IN ('indefinido','plazo_fijo','servicios_profesionales','medio_tiempo','por_turnos')),
    contract_end_date  date,                   -- obligatorio en plazo fijo
    work_shift_type    text CHECK (work_shift_type IN ('diurna','mixta','nocturna')),
    weekly_hours       numeric(5,2) CHECK (weekly_hours IS NULL OR (weekly_hours > 0 AND weekly_hours <= 72)),
    employee_status    text NOT NULL DEFAULT 'active' CHECK (employee_status IN ('active','suspended','on_leave','terminated')),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    CHECK (termination_date IS NULL OR hire_date IS NULL OR termination_date >= hire_date),
    FOREIGN KEY (tenant_id, manager_employee_id) REFERENCES hr.employees (tenant_id, id),
    CHECK (manager_employee_id IS NULL OR manager_employee_id <> id),
    CHECK (document_type <> 'DPI' OR document_number IS NULL OR document_number ~ '^[0-9]{13}$'),
    CHECK (birth_date IS NULL OR hire_date IS NULL OR birth_date < hire_date),
    CHECK (employee_status <> 'terminated' OR termination_date IS NOT NULL),
    CHECK (contract_type <> 'plazo_fijo' OR contract_end_date IS NOT NULL)
);
CREATE UNIQUE INDEX employees_document_uq ON hr.employees (tenant_id, document_type, document_number) WHERE document_number IS NOT NULL;
CREATE INDEX employees_manager_idx ON hr.employees (tenant_id, manager_employee_id) WHERE manager_employee_id IS NOT NULL;
CREATE UNIQUE INDEX employees_biometric_uq ON hr.employees (tenant_id, biometric_code) WHERE biometric_code IS NOT NULL;
CREATE INDEX employees_alias_idx ON hr.employees (tenant_id, lower(alias));

-- Horarios planificados
CREATE TABLE hr.shift_schedules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id     uuid NOT NULL,
    branch_id       uuid,
    work_date       date NOT NULL,
    planned_start   timestamptz NOT NULL,
    planned_end     timestamptz NOT NULL,
    role            text,
    notes           text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    CHECK (planned_end > planned_start)
);
CREATE INDEX shift_schedules_date_idx ON hr.shift_schedules (tenant_id, work_date);

-- Marcas del biométrico (DataBiometrico: ID, Nombre, Marca, Tipo, Hora, Esperada, Diferencia)
CREATE TABLE hr.attendance_punches (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    employee_id      uuid,
    biometric_code   text,
    punch_at         timestamptz NOT NULL,
    punch_type       text NOT NULL CHECK (punch_type IN ('entrada','salida','pausa_inicio','pausa_fin','desconocido')),
    work_date        date NOT NULL,
    expected_at      timestamptz,
    diff_minutes     integer,                  -- negativo = tarde (como en la hoja)
    device_code      text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id)
);
CREATE INDEX attendance_emp_date_idx ON hr.attendance_punches (tenant_id, employee_id, work_date);

-- =============================================================================
-- MÓDULO FIN – parte 1: catálogo de cuentas y socios
-- =============================================================================
-- Catálogo de cuentas / categorías financieras. Reemplaza las 237 categorías de
-- app de finanzas (grupo > categoría > subcategoría). pl_group replica las columnas de
-- Segmentación de gastos y filas de resultados de la app de finanzas.
CREATE TABLE fin.accounts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code              text NOT NULL,           -- '4.1.01', '5.2.03'...
    name              text NOT NULL,
    parent_id         uuid,
    account_class     text NOT NULL CHECK (account_class IN ('income','cogs','expense','asset','liability','equity','transfer','other')),
    pl_group          text CHECK (pl_group IN (
                        'ventas_tarjeta','ventas_efectivo','ventas_eventos','otros_ingresos',
                        'licores','insumos','cocina','propinas','sueldos','prestaciones',
                        'gastos_fijos','fiscales','cortesias_casa','marketing','mantenimiento',
                        'financieros','cajas_chicas','inversiones','utilidades','otros_gastos',
                        'no_operativo')),
    normal_balance    text NOT NULL CHECK (normal_balance IN ('debit','credit')),  -- naturaleza; si se omite, la deduce acct.fn_account_defaults() según la clase
    allow_posting     boolean NOT NULL DEFAULT true,   -- false = cuenta de mayor/agrupación (no recibe líneas de póliza)
    bs_group          text CHECK (bs_group IN ('cash','receivables','inventory','other_current_asset','fixed_asset','other_non_current_asset',
                                               'accounts_payable','other_current_liability','financial_debt_current','non_current_liability')),   -- v2.2: clasificación del Balance (corriente/no corriente) para índices y flujo de caja
    is_deductible     boolean NOT NULL DEFAULT true,   -- app de finanzas tiene categorías "NO DEDUCIBLE"
    requires_fel      boolean NOT NULL DEFAULT false,
    business_unit_id  uuid,
    legacy_wallet_category_id text,            -- trazabilidad de migración
    is_active         boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, parent_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    CHECK (parent_id IS NULL OR parent_id <> id),
    CHECK (bs_group IS NULL
           OR (bs_group IN ('cash','receivables','inventory','other_current_asset','fixed_asset','other_non_current_asset') AND account_class IN ('asset','transfer'))
           OR (bs_group IN ('accounts_payable','other_current_liability','financial_debt_current','non_current_liability') AND account_class = 'liability'))
);
CREATE UNIQUE INDEX accounts_wallet_uq ON fin.accounts (tenant_id, legacy_wallet_category_id) WHERE legacy_wallet_category_id IS NOT NULL;

-- Socios y su participación (% a distribuir, cantidad de socios)
CREATE TABLE fin.partners (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    full_name     text NOT NULL,
    role          text,                        -- 'director creativo', 'operaciones', 'administración y finanzas'
    share_pct     numeric(7,4) NOT NULL CHECK (share_pct >= 0 AND share_pct <= 100),   -- participación actual; 0 = socio retirado (v2.2: un socio entrante nace en 0 y recibe su % por cesión)
    phone_whatsapp text,
    valid_from    date NOT NULL DEFAULT CURRENT_DATE,
    valid_to      date,
    partner_type  text NOT NULL DEFAULT 'individual' CHECK (partner_type IN ('individual','company')),   -- v2.2
    tax_id        text,                        -- NIT / CUI del socio (v2.2)
    shares_held   numeric(18,4) NOT NULL DEFAULT 0 CHECK (shares_held >= 0),   -- acciones o cuotas de capital (v2.2)
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    CHECK (valid_to IS NULL OR valid_to >= valid_from)
);

-- =============================================================================
-- MÓDULO BANK (bancos)
-- =============================================================================
CREATE TABLE bank.bank_accounts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bank_name          text NOT NULL DEFAULT 'Banco',
    account_number     text NOT NULL,          -- tal como lo exporta el banco (ej. 9 dígitos banco)
    account_last4      text GENERATED ALWAYS AS (right(account_number, 4)) STORED,
    holder_name        text,                   -- razón social o persona
    is_company_owned   boolean NOT NULL DEFAULT true, -- algunas cuentas operativas son personales de socios
    currency           core.currency_code NOT NULL DEFAULT 'GTQ',
    account_type       text NOT NULL DEFAULT 'monetaria' CHECK (account_type IN ('monetaria','ahorro','tarjeta_credito','inversion','otra')),
    purpose            text,                   -- 'liquidaciones POS', 'pasivos', 'hielo', 'dólares'
    business_unit_id   uuid,
    is_active          boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, bank_name, account_number),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id)
);

-- Encabezado del estado de cuenta banco: Saldo Inicial, Saldo en Libros,
-- Retenidos y diferidos, Saldo Disponible.
CREATE TABLE bank.statements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bank_account_id     uuid NOT NULL,
    period_from         date NOT NULL,
    period_to           date NOT NULL,
    generated_at        timestamptz,
    opening_balance     core.money,
    book_balance        core.money,
    held_deferred       core.money,
    available_balance   core.money,
    total_debits        core.money,
    total_credits       core.money,
    attachment_id       uuid,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    CHECK (period_to >= period_from)
);
CREATE INDEX statements_acct_period_idx ON bank.statements (tenant_id, bank_account_id, period_to DESC);

-- Reglas de clasificación (código banco + patrón de descripción -> tipo y cuenta)
-- Códigos observados: L1 (LIQ POS), MD/TF/DB (transferencias/ACH), DP (depósito),
-- MT (mantenimiento), 3O (intereses), 3Q (retención de intereses/ISR).
CREATE TABLE bank.classification_rules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bank_name            text NOT NULL DEFAULT 'Banco',
    bank_code            text,
    description_pattern  text,                 -- regex, ej. '^AFI[0-9]+ LIQ[0-9]+'
    direction            text CHECK (direction IN ('debit','credit')),
    movement_type        text NOT NULL,
    account_id           uuid,
    priority             integer NOT NULL DEFAULT 100,
    is_active            boolean NOT NULL DEFAULT true,
    notes                text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    CHECK (bank_code IS NOT NULL OR description_pattern IS NOT NULL)
);

-- Movimientos bancarios (columnas banco: Fecha, Referencia, Código, Descripción,
-- Débitos, Créditos, Balance). OJO: banco repite referencias ("Ref banco 0" en ACH
-- PRONTO), por eso la idempotencia usa dedupe_key = hash de la fila completa.
CREATE TABLE bank.movements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bank_account_id     uuid NOT NULL,
    statement_id        uuid,
    posted_date         date NOT NULL,
    value_date          date,
    reference           text,
    bank_code           text,
    description         text NOT NULL,
    debit               core.money NOT NULL DEFAULT 0 CHECK (debit >= 0),
    credit              core.money NOT NULL DEFAULT 0 CHECK (credit >= 0),
    amount              core.money GENERATED ALWAYS AS (credit - debit) STORED,
    running_balance     core.money,
    movement_type       text NOT NULL DEFAULT 'unclassified' CHECK (movement_type IN (
                          'card_settlement','ach_in','ach_out','transfer_in','transfer_out',
                          'cash_deposit','check','fee','interest','tax_withholding','payroll',
                          'supplier_payment','service_payment','card_payment','loan','owner_draw',
                          'reversal','other','unclassified')),
    classification_status text NOT NULL DEFAULT 'pending'
                        CHECK (classification_status IN ('pending','auto','confirmed','needs_review')),
    account_id          uuid,                  -- categoría contable
    supplier_id         uuid,
    employee_id         uuid,
    counterparty        text,
    affiliate_code      text,                  -- 'AFI96881002' en LIQ POS
    settlement_ref      text,                  -- '63409073133' -> referencia de liquidación
    classified_by_rule_id uuid,
    dedupe_key          text NOT NULL,         -- sha256(fecha|ref|código|desc|débito|crédito|saldo|n)
    notes               text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, statement_id) REFERENCES bank.statements (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, classified_by_rule_id) REFERENCES bank.classification_rules (tenant_id, id),
    UNIQUE (tenant_id, bank_account_id, dedupe_key),
    CHECK ((debit = 0) <> (credit = 0) OR (debit = 0 AND credit = 0))
);
CREATE INDEX bank_movements_acct_date_idx ON bank.movements (tenant_id, bank_account_id, posted_date DESC);
CREATE INDEX bank_movements_pending_idx ON bank.movements (tenant_id, posted_date) WHERE classification_status IN ('pending','needs_review');
CREATE INDEX bank_movements_type_idx ON bank.movements (tenant_id, movement_type, posted_date);

-- Saldos por cuenta en un momento (cruce de saldos banco vs libros)
CREATE TABLE bank.balance_snapshots (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bank_account_id    uuid NOT NULL,
    as_of              timestamptz NOT NULL,
    book_balance       core.money NOT NULL,
    available_balance  core.money,
    held_deferred      core.money,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    UNIQUE (tenant_id, bank_account_id, as_of)
);

-- =============================================================================
-- FIN – cajas y cuentas de dinero (las 22 "cuentas" de app de finanzas: Efectivo Ventas,
-- Caja de gastos, Cajas chicas, Efectivo bar $, cuentas bancarias, Micro préstamos...)
-- =============================================================================
CREATE TABLE fin.money_accounts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    name                   text NOT NULL,
    kind                   text NOT NULL CHECK (kind IN ('bank','cash_sales','cash_expenses','petty_cash','change_fund','cash_usd','employee_loans','partner_loans','investment','credit_card','clearing','other')),
    currency               core.currency_code NOT NULL DEFAULT 'GTQ',
    bank_account_id        uuid,
    custodian_employee_id  uuid,               -- responsable de caja chica
    business_unit_id       uuid,
    opening_balance        core.money NOT NULL DEFAULT 0,
    exclude_from_pnl       boolean NOT NULL DEFAULT false,
    legacy_wallet_account_id text,
    is_active              boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, name),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, custodian_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    CHECK (kind <> 'bank' OR bank_account_id IS NOT NULL)
);
CREATE UNIQUE INDEX money_accounts_wallet_uq ON fin.money_accounts (tenant_id, legacy_wallet_account_id) WHERE legacy_wallet_account_id IS NOT NULL;
