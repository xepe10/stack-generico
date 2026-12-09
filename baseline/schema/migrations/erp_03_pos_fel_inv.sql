-- =============================================================================
-- MÓDULO POS (caja, ventas, propinas, eventos)
-- =============================================================================

-- Terminales de tarjeta (ej. terminal 35225334 / 35613880, afiliado AFI96881002)
CREATE TABLE pos.terminals (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id                uuid,
    processor                text NOT NULL DEFAULT 'Banco',
    terminal_code            text NOT NULL,
    affiliate_code           text,
    settles_to_bank_account_id uuid,
    label                    text,
    is_active                boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, processor, terminal_code),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, settles_to_bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id)
);

-- Día operativo: columna vertebral para saber qué falta ("FALTA") por día.
CREATE TABLE pos.business_days (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id        uuid NOT NULL,
    business_date    date NOT NULL,
    status           text NOT NULL DEFAULT 'open' CHECK (status IN ('open','closed','no_sales','venue_closed','private_event')),
    sales_status     text NOT NULL DEFAULT 'missing' CHECK (sales_status IN ('missing','partial','complete')),
    inventory_status text NOT NULL DEFAULT 'missing' CHECK (inventory_status IN ('missing','accumulated','complete','not_applicable')),
    bank_status      text NOT NULL DEFAULT 'missing' CHECK (bank_status IN ('missing','partial','complete','not_applicable')),
    guests_count     integer CHECK (guests_count IS NULL OR guests_count >= 0),
    notes            text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    UNIQUE (tenant_id, branch_id, business_date)
);

-- Cierre de turno. Combina el "corte" del personal (WhatsApp) con el reporte del
-- sistema POS (órdenes y pagos) y el cuadre de efectivo.
-- Columnas de "Registro de cierres": Tarjeta, propina, Total Tarjeta, Efectivo Q,
-- Efectivo $, BITCOINS, Total Venta, total_venta_*_sistema, Diferencia, Cambio $.
-- Cuando el POS junta dos días en un cierre: closing_kind='combined' + covers_from/to.
CREATE TABLE pos.shift_closings (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id              uuid NOT NULL,
    business_date          date NOT NULL,      -- día de negocio al que se atribuye
    shift_label            text NOT NULL DEFAULT 'noche',
    closing_kind           text NOT NULL DEFAULT 'single' CHECK (closing_kind IN ('single','combined','partial','correction')),
    covers_from            date NOT NULL,
    covers_to              date NOT NULL,
    opened_at              timestamptz,
    closed_at              timestamptz,
    cashier_employee_id    uuid,
    -- Reportado por el personal (corte)
    reported_card_base     core.money,         -- tarjeta sin propina
    reported_card_tips     core.money,
    reported_card_total    core.money,
    reported_cash_gtq      core.money,
    reported_cash_usd      core.money,         -- en USD
    usd_fx_rate            numeric(12,6),      -- "Cambio $"
    reported_crypto_gtq    core.money,         -- "BITCOINS"
    reported_other_gtq     core.money,
    reported_total         core.money,
    -- Sistema POS
    system_net_sales       core.money,         -- ventas antes de recargo
    system_service_charge  core.money,         -- recargo/propina sugerida (ej. 10 %)
    system_total           core.money,
    system_cash            core.money,
    system_card            core.money,
    system_usd             core.money,
    discounts_total        core.money NOT NULL DEFAULT 0,
    courtesies_total       core.money NOT NULL DEFAULT 0,  -- cortesías
    voids_total            core.money NOT NULL DEFAULT 0,
    guests_count           integer,
    transactions_count     integer,
    -- Cuadre de efectivo
    opening_float          core.money,
    cash_expected          core.money,
    cash_counted           core.money,
    cash_difference        core.money GENERATED ALWAYS AS (cash_counted - cash_expected) STORED,
    reported_vs_system_diff core.money GENERATED ALWAYS AS (reported_total - system_total) STORED,
    status                 text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','validated','approved','rejected','superseded')),
    approved_by_user_id    uuid,
    approved_at            timestamptz,
    notes                  text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, cashier_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, approved_by_user_id) REFERENCES platform.app_users (tenant_id, id),
    CHECK (covers_to >= covers_from),
    CHECK (business_date BETWEEN covers_from AND covers_to),
    CHECK (closing_kind = 'combined' OR covers_from = covers_to OR closing_kind = 'correction')
);
-- Un cierre vigente por sucursal/turno/día
CREATE UNIQUE INDEX shift_closings_active_uq ON pos.shift_closings (tenant_id, branch_id, business_date, shift_label)
    WHERE status <> 'superseded' AND closing_kind <> 'correction';
CREATE INDEX shift_closings_date_idx ON pos.shift_closings (tenant_id, business_date DESC);

-- Detalle de pagos por método y fuente (reportado / sistema / terminal)
CREATE TABLE pos.closing_payments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    shift_closing_id   uuid NOT NULL,
    payment_method_id  uuid NOT NULL,
    source             text NOT NULL CHECK (source IN ('reported','system','terminal','counted')),
    amount             core.money NOT NULL,
    tip_amount         core.money NOT NULL DEFAULT 0,
    currency           core.currency_code NOT NULL DEFAULT 'GTQ',
    amount_gtq         core.money,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, payment_method_id) REFERENCES core.payment_methods (tenant_id, id),
    UNIQUE (tenant_id, shift_closing_id, payment_method_id, source)
);

-- Lotes de terminal por cierre (slip: terminal, lote, total, base, propina)
CREATE TABLE pos.card_batches (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    shift_closing_id  uuid,
    terminal_id       uuid NOT NULL,
    batch_number      text NOT NULL,           -- '000141'
    business_date     date NOT NULL,
    closed_at         timestamptz,
    base_amount       core.money NOT NULL DEFAULT 0,
    tip_amount        core.money NOT NULL DEFAULT 0,
    total_amount      core.money NOT NULL,
    transactions_count integer,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id),
    FOREIGN KEY (tenant_id, terminal_id) REFERENCES pos.terminals (tenant_id, id),
    UNIQUE (tenant_id, terminal_id, batch_number),
    CHECK (abs(total_amount - (base_amount + tip_amount)) <= 0.05 OR (base_amount = 0 AND tip_amount = 0))
);
CREATE INDEX card_batches_date_idx ON pos.card_batches (tenant_id, business_date);

-- Productos de venta del POS (cócteles, platos). En FEL aparecen como "COCTELES AUTOR".
CREATE TABLE pos.menu_items (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    pos_item_code     text,
    name              text NOT NULL,
    category          text,
    business_unit_id  uuid,
    price             core.money CHECK (price IS NULL OR price >= 0),
    is_active         boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id)
);
CREATE UNIQUE INDEX menu_items_code_uq ON pos.menu_items (tenant_id, pos_item_code) WHERE pos_item_code IS NOT NULL;

-- Órdenes/ventas del POS (órdenes del POS) – opcional según el conector
CREATE TABLE pos.sales (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id         uuid NOT NULL,
    shift_closing_id  uuid,
    business_date     date NOT NULL,
    order_time        timestamptz NOT NULL,
    pos_order_id      text,
    table_label       text,
    waiter_employee_id uuid,
    customer_id       uuid,
    guests            integer,
    subtotal          core.money NOT NULL DEFAULT 0,
    discount          core.money NOT NULL DEFAULT 0,
    service_charge    core.money NOT NULL DEFAULT 0,
    tax_vat           core.money NOT NULL DEFAULT 0,
    total             core.money NOT NULL,
    status            text NOT NULL DEFAULT 'closed' CHECK (status IN ('open','closed','void','courtesy')),
    fel_document_id   uuid,                    -- FK diferida
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id),
    FOREIGN KEY (tenant_id, waiter_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id)
);
CREATE INDEX sales_date_idx ON pos.sales (tenant_id, branch_id, business_date);

CREATE TABLE pos.sale_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sale_id        uuid NOT NULL,
    line_no        integer NOT NULL,
    menu_item_id   uuid,
    description    text NOT NULL,
    quantity       core.qty NOT NULL,
    unit_price     core.money NOT NULL,
    discount       core.money NOT NULL DEFAULT 0,
    line_total     core.money NOT NULL,
    is_courtesy    boolean NOT NULL DEFAULT false,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sale_id) REFERENCES pos.sales (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, menu_item_id) REFERENCES pos.menu_items (tenant_id, id),
    UNIQUE (tenant_id, sale_id, line_no)
);

CREATE TABLE pos.sale_payments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sale_id            uuid NOT NULL,
    payment_method_id  uuid NOT NULL,
    paid_at            timestamptz,
    amount             core.money NOT NULL,
    tip_amount         core.money NOT NULL DEFAULT 0,
    currency           core.currency_code NOT NULL DEFAULT 'GTQ',
    card_batch_id      uuid,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sale_id) REFERENCES pos.sales (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, payment_method_id) REFERENCES core.payment_methods (tenant_id, id),
    FOREIGN KEY (tenant_id, card_batch_id) REFERENCES pos.card_batches (tenant_id, id)
);

-- Propinas del día ("Propinas": Fecha, Asistentes, Propina; "Registro de cierres":
-- propinafinal, Propinaservicio/limpieza/admin, Asistentesservicio/limpieza/admin)
CREATE TABLE pos.tip_pools (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id          uuid NOT NULL,
    business_date      date NOT NULL,
    shift_closing_id   uuid,
    total_tips         core.money NOT NULL CHECK (total_tips >= 0),
    attendees_count    numeric(6,2),
    pool_service       core.money,
    pool_cleaning      core.money,
    pool_admin         core.money,
    distribution_rule  text,                   -- versión/regla de reparto aplicada
    status             text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','paid')),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id),
    UNIQUE (tenant_id, branch_id, business_date)
);

CREATE TABLE pos.tip_allocations (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    tip_pool_id          uuid NOT NULL,
    employee_id          uuid NOT NULL,
    tip_group            text NOT NULL CHECK (tip_group IN ('servicio','limpieza','admin')),
    shares               numeric(6,2) NOT NULL DEFAULT 1,   -- 1 = asistió turno completo
    amount               core.money NOT NULL CHECK (amount >= 0),
    paid_transaction_id  uuid,                 -- FK diferida a fin.transactions
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, tip_pool_id) REFERENCES pos.tip_pools (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    UNIQUE (tenant_id, tip_pool_id, employee_id)
);

-- Eventos privados ("Registro de eventos": Nombre, Precio final, Anticipo, Pago
-- anticipo, Pago final, Total, Cuenta, Estado, Asistentes, Bartenders, Ayudantes,
-- Administrativo, Total personal, Gastos, Contacto)
CREATE TABLE pos.events (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id          uuid,
    business_unit_id   uuid,
    event_date         date NOT NULL,
    name               text NOT NULL,
    customer_id        uuid,
    contact            text,
    guests_count       integer,
    final_price        core.money NOT NULL CHECK (final_price >= 0),
    deposit_amount     core.money NOT NULL DEFAULT 0,
    deposit_paid_on    date,
    final_payment_amount core.money NOT NULL DEFAULT 0,
    final_paid_on      date,
    collected_total    core.money GENERATED ALWAYS AS (
                         COALESCE(CASE WHEN deposit_paid_on IS NOT NULL THEN deposit_amount END, 0)
                       + COALESCE(CASE WHEN final_paid_on  IS NOT NULL THEN final_payment_amount END, 0)) STORED,
    money_account_id   uuid,                   -- "Cuenta" donde se cobró (FK diferida)
    staff_cost         core.money NOT NULL DEFAULT 0,
    other_costs        core.money NOT NULL DEFAULT 0,
    status             text NOT NULL DEFAULT 'quoted' CHECK (status IN ('quoted','confirmed','deposit_paid','paid','cancelled')),
    fel_document_id    uuid,
    notes              text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id)
);
CREATE INDEX events_date_idx ON pos.events (tenant_id, event_date);

CREATE TABLE pos.event_staff (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    event_id      uuid NOT NULL,
    employee_id   uuid NOT NULL,
    role          text NOT NULL CHECK (role IN ('bartender','ayudante','administrativo','cocina','otro')),
    amount        core.money NOT NULL DEFAULT 0,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, event_id) REFERENCES pos.events (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    UNIQUE (tenant_id, event_id, employee_id, role)
);

-- Depósitos de efectivo al banco ligados a uno o varios cierres
CREATE TABLE pos.cash_deposits (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    from_money_account_id uuid,                -- caja origen (FK diferida)
    bank_account_id       uuid NOT NULL,
    deposit_date          date NOT NULL,
    amount                core.money NOT NULL CHECK (amount > 0),
    currency              core.currency_code NOT NULL DEFAULT 'GTQ',
    slip_reference        text,
    bank_movement_id      uuid,
    deposited_by_employee_id uuid,
    status                text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','matched','discrepancy')),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, deposited_by_employee_id) REFERENCES hr.employees (tenant_id, id)
);

CREATE TABLE pos.cash_deposit_closings (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    cash_deposit_id   uuid NOT NULL,
    shift_closing_id  uuid NOT NULL,
    amount            core.money NOT NULL,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, cash_deposit_id) REFERENCES pos.cash_deposits (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id),
    UNIQUE (tenant_id, cash_deposit_id, shift_closing_id)
);

-- =============================================================================
-- BANK – liquidaciones de tarjeta (LIQ POS)
-- Regla de negocio: bruto del lote = neto LIQ + retención. Fecha de operación (día de
-- negocio) ≠ fecha banco. Requiere OK del dueño antes de pasar a Caja.
-- =============================================================================
CREATE TABLE bank.card_settlements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    bank_account_id       uuid NOT NULL,
    terminal_id           uuid,
    card_batch_id         uuid,
    shift_closing_id      uuid,
    batch_number          text,                -- lote '000203'
    settlement_ref        text NOT NULL,       -- ref '409880411'
    operation_date        date NOT NULL,       -- día de negocio
    bank_date             date,
    gross_amount          core.money NOT NULL CHECK (gross_amount >= 0),
    commission_amount     core.money NOT NULL DEFAULT 0,
    vat_withholding       core.money NOT NULL DEFAULT 0,
    isr_withholding       core.money NOT NULL DEFAULT 0,
    other_deductions      core.money NOT NULL DEFAULT 0,
    deductions_total      core.money GENERATED ALWAYS AS (commission_amount + vat_withholding + isr_withholding + other_deductions) STORED,
    net_amount            core.money NOT NULL,
    bank_movement_id      uuid,
    status                text NOT NULL DEFAULT 'detected' CHECK (status IN ('detected','pending_approval','approved','posted','disputed','rejected')),
    approval_request_id   uuid,
    posted_at             timestamptz,
    notes                 text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_account_id) REFERENCES bank.bank_accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, terminal_id) REFERENCES pos.terminals (tenant_id, id),
    FOREIGN KEY (tenant_id, card_batch_id) REFERENCES pos.card_batches (tenant_id, id),
    FOREIGN KEY (tenant_id, shift_closing_id) REFERENCES pos.shift_closings (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    UNIQUE (tenant_id, bank_account_id, settlement_ref),
    CHECK (abs(gross_amount - net_amount - (commission_amount + vat_withholding + isr_withholding + other_deductions)) <= 0.02)
);
CREATE INDEX card_settlements_op_idx ON bank.card_settlements (tenant_id, operation_date);
CREATE INDEX card_settlements_pending_idx ON bank.card_settlements (tenant_id, status) WHERE status IN ('detected','pending_approval','disputed');
CREATE UNIQUE INDEX card_settlements_batch_uq ON bank.card_settlements (tenant_id, card_batch_id) WHERE card_batch_id IS NOT NULL;

-- =============================================================================
-- MÓDULO FEL (DTE de la SAT). Columnas reales de la hoja de facturación:
-- Fecha de emisión, Serie, Número, Autorización (UUID), Tipo DTE, NIT emisor,
-- Nombre emisor, NIT receptor, Nombre receptor, Moneda, Monto sin IVA, IVA,
-- Total, Estado. Detalle: No. línea, Bien/Servicio, Cantidad, Unidad de medida,
-- Descripción, Precio unitario, Precio, Descuento, Monto gravable, IVA, Total línea.
-- Nota: los DTE recibidos traen montos con 6 decimales (ej. 1377.498214), por eso
-- base e IVA usan numeric(16,6) y el total queda en core.money.
-- =============================================================================
CREATE TABLE fel.documents (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    direction          text NOT NULL CHECK (direction IN ('issued','received')),
    authorization_uuid uuid NOT NULL,
    series             text NOT NULL,
    number             text NOT NULL,
    dte_type           text NOT NULL CHECK (dte_type IN ('FACT','FCAM','FPEQ','FCAP','FESP','NABN','RDON','RECI','NDEB','NCRE','FAAE','FACA','FCCA','FAPE','FCPE','FAFE','FCFE','OTRO')),
    issued_at          timestamptz,
    issue_date         date NOT NULL,
    issuer_nit         core.nit NOT NULL,
    issuer_name        text,
    receiver_nit       core.nit NOT NULL,      -- 'CF' consumidor final
    receiver_name      text,
    currency           core.currency_code NOT NULL DEFAULT 'GTQ',
    net_amount         numeric(16,6) NOT NULL,  -- Monto sin IVA
    vat_amount         numeric(16,6) NOT NULL DEFAULT 0,
    total              core.money NOT NULL,
    status             text NOT NULL DEFAULT 'vigente' CHECK (status IN ('vigente','anulado')),
    cancelled_at       timestamptz,
    referenced_document_id uuid,               -- NCRE/NDEB -> documento original
    supplier_id        uuid,
    customer_id        uuid,
    business_unit_id   uuid,
    business_date      date,                   -- para cruzar con caja (emitidos)
    certifier          text,
    xml_attachment_id  uuid,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, referenced_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, xml_attachment_id) REFERENCES core.attachments (tenant_id, id),
    UNIQUE (tenant_id, authorization_uuid),
    CHECK (abs(net_amount + vat_amount - total) <= 0.05),
    CHECK (status = 'vigente' OR cancelled_at IS NOT NULL OR status = 'anulado')
);
CREATE INDEX fel_docs_date_idx ON fel.documents (tenant_id, direction, issue_date);
CREATE INDEX fel_docs_issuer_idx ON fel.documents (tenant_id, issuer_nit);

CREATE TABLE fel.document_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    document_id        uuid NOT NULL,
    line_no            integer NOT NULL,
    good_or_service    char(1) NOT NULL CHECK (good_or_service IN ('B','S')),
    quantity           numeric(16,6) NOT NULL,
    unit_of_measure    text,
    description        text NOT NULL,
    unit_price         numeric(16,6) NOT NULL,
    price              numeric(16,6) NOT NULL,
    discount           numeric(16,6) NOT NULL DEFAULT 0,
    taxable_amount     numeric(16,6) NOT NULL,
    vat_amount         numeric(16,6) NOT NULL DEFAULT 0,
    line_total         numeric(16,6) NOT NULL,
    product_id         uuid,                   -- mapeo a inv.products (recibidos)
    menu_item_id       uuid,                   -- mapeo a pos.menu_items (emitidos)
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, document_id) REFERENCES fel.documents (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, menu_item_id) REFERENCES pos.menu_items (tenant_id, id),
    UNIQUE (tenant_id, document_id, line_no)
);

-- Retenciones IVA/ISR (constancias de retención; agentes retenedores)
CREATE TABLE fel.withholdings (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    document_id        uuid,
    tax_type           text NOT NULL CHECK (tax_type IN ('IVA','ISR','ISO','OTRO')),
    role               text NOT NULL CHECK (role IN ('withheld_from_us','withheld_by_us')),
    certificate_number text,
    withholding_date   date NOT NULL,
    agent_nit          core.nit,
    base_amount        core.money,
    rate_pct           numeric(6,3),
    amount             core.money NOT NULL CHECK (amount >= 0),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, document_id) REFERENCES fel.documents (tenant_id, id)
);

-- =============================================================================
-- MÓDULO INV (sistema de inventario)
-- =============================================================================
-- Bodegas / barras
CREATE TABLE inv.locations (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id      uuid,
    name           text NOT NULL,
    location_type  text NOT NULL DEFAULT 'bar' CHECK (location_type IN ('warehouse','bar','kitchen','production','event','other')),
    is_active      boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    UNIQUE (tenant_id, name)
);

-- Categorías (Tequila, Gin, Mezcales, Ron, Whisky Esc/Am, Vodka, Amaros,
-- Vermouths y encabezados, Mixers, Velas, Servilletas, Hielo, Licores...)
-- family = familia operativa del reporte de consumo (Licores / Mixers / Insumos / Otros)
CREATE TABLE inv.categories (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    name          text NOT NULL,
    family        text NOT NULL DEFAULT 'otros' CHECK (family IN ('licores','mixers','insumos','cocina','hielo','merch','otros')),
    parent_id     uuid,
    is_active     boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, parent_id) REFERENCES inv.categories (tenant_id, id),
    UNIQUE (tenant_id, name)
);

CREATE TABLE inv.units (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code          text NOT NULL,               -- 'botella','unidad','oz','ml','lb','kg'
    name          text NOT NULL,
    base_unit_code text,
    factor_to_base numeric(14,6) CHECK (factor_to_base IS NULL OR factor_to_base > 0),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code)
);

-- Maestro de productos (sistema de inventario: id, sku, nombre, es_insumo, itemcostocalculo,
-- tipo, unidad, proveedor, costo, costo_estandar, costo_promedio,
-- costo_ultima_compra, precio_venta, categoria, stock, stock_minimo, exento_de_iva)
CREATE TABLE inv.products (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sku                  text,
    name                 text NOT NULL,
    category_id          uuid,
    unit_id              uuid,
    product_type         text NOT NULL DEFAULT 'inventariable' CHECK (product_type IN ('inventariable','insumo','produccion','servicio','no_inventariable')),
    is_input             boolean NOT NULL DEFAULT false,      -- es_insumo
    cost_method          text NOT NULL DEFAULT 'promedio' CHECK (cost_method IN ('promedio','estandar','ultima_compra')),
    cost_avg             core.unit_cost,
    cost_standard        core.unit_cost,
    cost_last_purchase   core.unit_cost,
    sale_price           core.money,
    container_size_ml    numeric(10,2),
    default_supplier_id  uuid,
    min_stock            core.qty,
    reorder_qty          core.qty,
    vat_exempt           boolean NOT NULL DEFAULT false,
    cost_quality_flag    text NOT NULL DEFAULT 'ok' CHECK (cost_quality_flag IN ('ok','suspicious_low','suspicious_high','missing','zero')),
    is_active            boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, category_id) REFERENCES inv.categories (tenant_id, id),
    FOREIGN KEY (tenant_id, unit_id) REFERENCES inv.units (tenant_id, id),
    FOREIGN KEY (tenant_id, default_supplier_id) REFERENCES core.suppliers (tenant_id, id)
);
CREATE UNIQUE INDEX products_sku_uq ON inv.products (tenant_id, sku) WHERE sku IS NOT NULL;
CREATE INDEX products_category_idx ON inv.products (tenant_id, category_id);
CREATE INDEX products_name_idx ON inv.products (tenant_id, lower(name));

ALTER TABLE fel.document_lines
  ADD FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id);

-- Historial de costo (para detectar Q0.01 y saltos anómalos)
CREATE TABLE inv.product_cost_history (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    product_id     uuid NOT NULL,
    effective_at   timestamptz NOT NULL,
    cost_avg       core.unit_cost,
    cost_last_purchase core.unit_cost,
    origin         text NOT NULL CHECK (origin IN ('sync','purchase','manual','correction')),
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id) ON DELETE CASCADE,
    UNIQUE (tenant_id, product_id, effective_at, origin)
);

-- Existencias por bodega en un momento (stock del maestro / conteo)
CREATE TABLE inv.stock_levels (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    product_id    uuid NOT NULL,
    location_id   uuid NOT NULL,
    as_of         timestamptz NOT NULL,
    quantity      core.qty NOT NULL,
    unit_cost     core.unit_cost,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id),
    FOREIGN KEY (tenant_id, location_id) REFERENCES inv.locations (tenant_id, id),
    UNIQUE (tenant_id, product_id, location_id, as_of)
);
CREATE INDEX stock_levels_latest_idx ON inv.stock_levels (tenant_id, location_id, product_id, as_of DESC);

-- Recetas / fichas técnicas (cóctel o plato -> insumos)
CREATE TABLE inv.recipes (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    menu_item_id    uuid,
    name            text NOT NULL,
    version         integer NOT NULL DEFAULT 1,
    yield_qty       core.qty NOT NULL DEFAULT 1,
    yield_unit      text NOT NULL DEFAULT 'porción',
    is_active       boolean NOT NULL DEFAULT true,
    valid_from      date NOT NULL DEFAULT CURRENT_DATE,
    notes           text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, menu_item_id) REFERENCES pos.menu_items (tenant_id, id),
    UNIQUE (tenant_id, name, version)
);

CREATE TABLE inv.recipe_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    recipe_id     uuid NOT NULL,
    product_id    uuid NOT NULL,
    quantity      core.qty NOT NULL CHECK (quantity > 0),
    unit_id       uuid,
    waste_pct     numeric(5,2) NOT NULL DEFAULT 0 CHECK (waste_pct >= 0 AND waste_pct < 100),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, recipe_id) REFERENCES inv.recipes (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id),
    FOREIGN KEY (tenant_id, unit_id) REFERENCES inv.units (tenant_id, id),
    UNIQUE (tenant_id, recipe_id, product_id)
);

-- Compras / órdenes de compra a proveedores (hoy implícitas en kardex: factura, proveedorfactura)
CREATE TABLE inv.purchases (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    supplier_id      uuid NOT NULL,
    location_id      uuid,
    order_date       date,
    received_date    date,
    status           text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','ordered','received','invoiced','cancelled')),
    invoice_ref      text,                     -- 'factura' en kardex
    fel_document_id  uuid,
    subtotal         core.money,
    vat_amount       core.money,
    total            core.money,
    notes            text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, location_id) REFERENCES inv.locations (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id)
);
CREATE INDEX purchases_date_idx ON inv.purchases (tenant_id, received_date);

CREATE TABLE inv.purchase_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    purchase_id   uuid NOT NULL,
    product_id    uuid NOT NULL,
    quantity      core.qty NOT NULL CHECK (quantity > 0),
    unit_cost     core.unit_cost NOT NULL CHECK (unit_cost >= 0),
    line_total    core.money NOT NULL,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, purchase_id) REFERENCES inv.purchases (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id)
);

-- Conteos físicos. is_accumulated + covers_from/to resuelve la regla:
-- "si el filtro de un día sale vacío, el consumo pasa al siguiente conteo".
CREATE TABLE inv.counts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    location_id       uuid NOT NULL,
    count_date        date NOT NULL,           -- noche contada (día de negocio)
    filter_date       date,                    -- fecha del filtro del sistema de inventario (N+1)
    covers_from       date NOT NULL,
    covers_to         date NOT NULL,
    is_accumulated    boolean GENERATED ALWAYS AS (covers_from < covers_to) STORED,
    counted_by_employee_id uuid,
    status            text NOT NULL DEFAULT 'processed' CHECK (status IN ('draft','processed','empty','voided')),
    notes             text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, location_id) REFERENCES inv.locations (tenant_id, id),
    FOREIGN KEY (tenant_id, counted_by_employee_id) REFERENCES hr.employees (tenant_id, id),
    CHECK (covers_to >= covers_from),
    CHECK (count_date = covers_to),
    -- Dos conteos de la misma barra no pueden cubrir los mismos días
    EXCLUDE USING gist (tenant_id WITH =, location_id WITH =,
                        daterange(covers_from, covers_to, '[]') WITH &&)
                 WHERE (status <> 'voided')
);

CREATE TABLE inv.count_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    count_id          uuid NOT NULL,
    product_id        uuid NOT NULL,
    counted_qty       core.qty,
    theoretical_qty   core.qty,
    difference_qty    core.qty GENERATED ALWAYS AS (counted_qty - theoretical_qty) STORED,
    unit_cost         core.unit_cost,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, count_id) REFERENCES inv.counts (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id),
    UNIQUE (tenant_id, count_id, product_id)
);

-- Kardex (columnas del sistema de inventario: idtransaccion, iditem, item, created_at,
-- ref_tabla, ref_tabla_id, factura, proveedorfactura, itemsucursaltraslado,
-- notacredito, itemproduccion, sucursal, idsucursal, usuario, tipotransaccion,
-- idtipotransaccion, cantidad, precio_unitario, subtotal, usuario_anulador,
-- fecha_anulacion, notas, cantidad_acumulada, subtipo)
CREATE TABLE inv.movements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    location_id           uuid NOT NULL,
    product_id            uuid NOT NULL,
    movement_type         text NOT NULL CHECK (movement_type IN ('purchase','sale_consumption','adjustment','transfer_in','transfer_out','production','credit_note','waste','count_adjustment','other')),
    source_txn_type       text,                -- tipotransaccion original ('Ajuste'...)
    source_txn_type_id    text,
    subtype               text,
    quantity              core.qty NOT NULL,   -- con signo (consumo = negativo)
    unit_cost             core.unit_cost,
    subtotal              numeric(16,4),
    occurred_at           timestamptz NOT NULL, -- created_at en el sistema de inventario
    filter_date           date,                -- fecha del filtro con que se descargó
    business_date         date NOT NULL,       -- noche atribuida (filter_date + offset)
    attribution_rule_id   uuid,
    count_id              uuid,                -- conteo al que pertenece el ajuste
    purchase_id           uuid,
    transfer_location_id  uuid,
    invoice_ref           text,
    supplier_name_raw     text,
    user_ref              text,                -- usuario que registró
    voided_by             text,
    voided_at             timestamptz,
    cumulative_qty        core.qty,
    ref_table             text,
    ref_table_id          text,
    notes                 text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, location_id) REFERENCES inv.locations (tenant_id, id),
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id),
    FOREIGN KEY (tenant_id, attribution_rule_id) REFERENCES platform.date_attribution_rules (tenant_id, id),
    FOREIGN KEY (tenant_id, count_id) REFERENCES inv.counts (tenant_id, id),
    FOREIGN KEY (tenant_id, purchase_id) REFERENCES inv.purchases (tenant_id, id),
    FOREIGN KEY (tenant_id, transfer_location_id) REFERENCES inv.locations (tenant_id, id)
);
CREATE INDEX inv_movements_bdate_idx ON inv.movements (tenant_id, location_id, business_date);
CREATE INDEX inv_movements_product_idx ON inv.movements (tenant_id, product_id, occurred_at DESC);
CREATE INDEX inv_movements_active_idx ON inv.movements (tenant_id, business_date) WHERE voided_at IS NULL;

-- Consumo al costo atribuido por día de negocio y familia (lo que hoy está en
-- Analitica > Inventario / Consolidados). Lo escribe el proceso
-- inventario.consumo_diario con su process_version; un conteo acumulado
-- genera una fila con covered_dates de varios días "sin repartir".
CREATE TABLE inv.daily_consumption (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id         uuid NOT NULL,
    location_id       uuid NOT NULL,
    business_date     date NOT NULL,           -- noche del conteo (último día cubierto)
    count_id          uuid,
    family            text NOT NULL CHECK (family IN ('licores','mixers','insumos','cocina','hielo','merch','otros','total')),
    cost_amount       core.money NOT NULL CHECK (cost_amount >= 0),
    sku_count         integer,
    coverage_status   text NOT NULL CHECK (coverage_status IN ('processed','accumulated','missing')),
    covered_dates     date[] NOT NULL,
    filter_date       date,
    process_version   text,
    notes             text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, location_id) REFERENCES inv.locations (tenant_id, id),
    FOREIGN KEY (tenant_id, count_id) REFERENCES inv.counts (tenant_id, id),
    UNIQUE (tenant_id, location_id, business_date, family),
    CHECK (business_date = ANY (covered_dates))
);
CREATE INDEX daily_consumption_date_idx ON inv.daily_consumption (tenant_id, branch_id, business_date);
