-- =============================================================================
-- MÓDULO CRM (v2.4): clientes, prospectos, flujos de venta, cotizaciones,
-- contratos, cobros ligados a FEL y contabilidad, ejecución de eventos o
-- proyectos, pagos a personal, viáticos y costos directos.
--
-- Genérico para cualquier negocio comercial (B2B, B2C, servicios, hotelería,
-- retail) y modela además las bodas y eventos privados: un contrato de
-- tipo «evento» se enlaza 1:1 con pos.events, que se mantiene sincronizado para
-- que los reportes anteriores sigan funcionando.
--
-- Seguridad: todas las tablas llevan tenant_id, FK compuestas, RLS forzado por
-- negocio y módulo 'crm'. Las tablas con dinero (plan de cobros, cobros, pagos a
-- personal y costos) exigen además el módulo 'fin': un agente público puede
-- recibir 'crm' (captura de prospectos, seguimiento, cotizaciones) pero nunca ve
-- cobros, pagos a personal ni costos.
--
-- Códigos de error:
--   CR001 conversión de prospecto no válida (ya convertido, perdido o sin calificar)
--   CR002 falta la aprobación humana o sigue pendiente
--   CR003 registro inmutable o cambio de estado no permitido
--   CR004 etapa o flujo de venta no válido (ganar sin cliente, reabrir un negocio cerrado)
--   CR005 cotización no válida (sin líneas, vencida, no aceptable)
--   CR006 contrato u orden no válido (cotización no aceptada, plan de cobros que no suma)
--   CR007 cobro no válido (excede el saldo, orden cancelada)
--   CR008 vínculo financiero no válido (transacción, banco o FEL que no corresponde)
--   CR009 contabilización imposible (faltan cuentas, servicio no prestado, anticipos sin póliza)
--   CR010 asignación de personal no válida (falta el vínculo de pago)
--   CR011 costo directo no válido (origen o FEL que no corresponde)
--   CR012 el evento o proyecto no se puede cerrar (pagos o costos pendientes)
-- =============================================================================

CREATE OR REPLACE FUNCTION crm.assert_human_approval(p_tenant uuid, p_approval uuid, p_what text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  SELECT a.status INTO v_status FROM platform.approval_requests a WHERE a.tenant_id = p_tenant AND a.id = p_approval;
  IF v_status IS NULL OR v_status NOT IN ('approved','executed') THEN
    RAISE EXCEPTION '% requiere una aprobación humana aprobada (estado actual: %)', p_what, COALESCE(v_status, 'ninguna')
      USING ERRCODE = 'CR002';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 1) Tipos de cliente, prospectos, clientes y contactos
-- ---------------------------------------------------------------------------
CREATE TABLE crm.customer_types (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code                    text NOT NULL,
    name                    text NOT NULL,                 -- 'Boda / Novios', 'Corporativo', 'Wedding planner', 'Mayorista'...
    description             text,
    default_pipeline_id     uuid,                          -- flujo de venta sugerido
    default_payment_terms_days integer NOT NULL DEFAULT 0 CHECK (default_payment_terms_days >= 0),
    default_credit_limit    core.money NOT NULL DEFAULT 0 CHECK (default_credit_limit >= 0),
    default_payment_plan    jsonb NOT NULL DEFAULT '[]'::jsonb,  -- [{"label":"Anticipo","kind":"anticipo","pct":50,"days_after_signature":0},...]
    max_discount_pct        numeric(5,2) CHECK (max_discount_pct BETWEEN 0 AND 100),  -- descuento sin aprobación humana
    requires_nit            boolean NOT NULL DEFAULT false,
    is_active               boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    CHECK (jsonb_typeof(default_payment_plan) = 'array')
);

CREATE TABLE crm.leads (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    full_name               text NOT NULL,
    company_name            text,
    email                   text,
    phone                   text,
    whatsapp                text,
    nit                     core.nit,
    channel                 text NOT NULL DEFAULT 'otro' CHECK (channel IN ('whatsapp','instagram','facebook','tiktok','referido','web','telefono','email','walk_in','feria','wedding_planner','otro')),
    source_detail           text,                          -- campaña, publicación, quién refirió
    referred_by_customer_id uuid,
    customer_type_id        uuid,
    owner_employee_id       uuid,                          -- responsable comercial
    business_unit_id        uuid,
    branch_id               uuid,
    interest                text,                          -- qué busca
    expected_date           date,                          -- fecha estimada del servicio o del cierre
    estimated_budget        core.money CHECK (estimated_budget IS NULL OR estimated_budget >= 0),
    currency                core.currency_code NOT NULL DEFAULT 'GTQ',
    guests_estimate         integer CHECK (guests_estimate IS NULL OR guests_estimate > 0),
    status                  text NOT NULL DEFAULT 'new' CHECK (status IN ('new','contacted','qualified','converted','lost')),
    first_contact_at        timestamptz,
    qualified_at            timestamptz,
    lost_reason             text,
    converted_customer_id   uuid,
    converted_deal_id       uuid,
    converted_at            timestamptz,
    metadata                jsonb NOT NULL DEFAULT '{}'::jsonb,
    notes                   text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, referred_by_customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_type_id)        REFERENCES crm.customer_types (tenant_id, id),
    FOREIGN KEY (tenant_id, owner_employee_id)       REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id)        REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id)               REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, converted_customer_id)   REFERENCES core.customers (tenant_id, id),
    CHECK (email IS NOT NULL OR phone IS NOT NULL OR whatsapp IS NOT NULL),
    CHECK (status <> 'lost' OR lost_reason IS NOT NULL),
    CHECK (status <> 'converted' OR (converted_customer_id IS NOT NULL AND converted_at IS NOT NULL)),
    CHECK (jsonb_typeof(metadata) = 'object')
);
CREATE INDEX leads_status_idx ON crm.leads (tenant_id, status, owner_employee_id);
CREATE INDEX leads_channel_idx ON crm.leads (tenant_id, channel, created_at);

-- Clientes: se amplía core.customers sin tocar sus columnas (customer_type queda como clase legada)
ALTER TABLE core.customers
  ADD COLUMN customer_type_id      uuid,
  ADD COLUMN source_lead_id        uuid,
  ADD COLUMN assigned_employee_id  uuid,
  ADD COLUMN lifecycle_stage       text NOT NULL DEFAULT 'active' CHECK (lifecycle_stage IN ('prospect','active','repeat','inactive','vip')),
  ADD COLUMN legal_name            text,
  ADD COLUMN billing_address       text,
  ADD COLUMN credit_limit          core.money NOT NULL DEFAULT 0 CHECK (credit_limit >= 0),
  ADD COLUMN payment_terms_days    integer NOT NULL DEFAULT 0 CHECK (payment_terms_days >= 0),
  ADD CONSTRAINT customers_type_fk     FOREIGN KEY (tenant_id, customer_type_id) REFERENCES crm.customer_types (tenant_id, id),
  ADD CONSTRAINT customers_lead_fk     FOREIGN KEY (tenant_id, source_lead_id) REFERENCES crm.leads (tenant_id, id),
  ADD CONSTRAINT customers_assigned_fk FOREIGN KEY (tenant_id, assigned_employee_id) REFERENCES hr.employees (tenant_id, id);
CREATE INDEX customers_type_idx ON core.customers (tenant_id, customer_type_id, lifecycle_stage);
CREATE UNIQUE INDEX customers_source_lead_uq ON core.customers (tenant_id, source_lead_id) WHERE source_lead_id IS NOT NULL;

CREATE TABLE crm.customer_contacts (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    customer_id     uuid NOT NULL,
    full_name       text NOT NULL,
    contact_role    text NOT NULL DEFAULT 'principal',      -- 'novia','novio','wedding planner','compras','contabilidad'...
    phone           text,
    whatsapp        text,
    email           text,
    is_primary      boolean NOT NULL DEFAULT false,
    is_billing      boolean NOT NULL DEFAULT false,
    birthday        date,
    is_active       boolean NOT NULL DEFAULT true,
    notes           text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id) ON DELETE CASCADE,
    UNIQUE (tenant_id, customer_id, id)
);
CREATE UNIQUE INDEX customer_contacts_primary_uq ON crm.customer_contacts (tenant_id, customer_id) WHERE is_primary AND is_active;

-- ---------------------------------------------------------------------------
-- 2) Flujos de venta, etapas, negocios (oportunidades), historial y actividades
-- ---------------------------------------------------------------------------
CREATE TABLE crm.pipelines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code              text NOT NULL,
    name              text NOT NULL,                 -- 'Eventos y bodas', 'Eventos corporativos', 'Ventas B2B'
    industry          text,                          -- línea de negocio o industria
    business_unit_id  uuid,
    default_currency  core.currency_code NOT NULL DEFAULT 'GTQ',
    is_active         boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id)
);
ALTER TABLE crm.customer_types ADD CONSTRAINT customer_types_pipeline_fk
  FOREIGN KEY (tenant_id, default_pipeline_id) REFERENCES crm.pipelines (tenant_id, id);

CREATE TABLE crm.pipeline_stages (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    pipeline_id          uuid NOT NULL,
    code                 text NOT NULL,
    name                 text NOT NULL,
    sort_order           integer NOT NULL CHECK (sort_order > 0),
    win_probability_pct  numeric(5,2) NOT NULL CHECK (win_probability_pct BETWEEN 0 AND 100),
    stage_kind           text NOT NULL DEFAULT 'open' CHECK (stage_kind IN ('open','won','lost')),
    sla_days             integer CHECK (sla_days IS NULL OR sla_days > 0),
    is_active            boolean NOT NULL DEFAULT true,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, pipeline_id) REFERENCES crm.pipelines (tenant_id, id) ON DELETE CASCADE,
    UNIQUE (tenant_id, pipeline_id, code),
    UNIQUE (tenant_id, pipeline_id, sort_order),
    UNIQUE (tenant_id, pipeline_id, id),
    CHECK (stage_kind <> 'won'  OR win_probability_pct = 100),
    CHECK (stage_kind <> 'lost' OR win_probability_pct = 0)
);

CREATE TABLE crm.deals (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    pipeline_id          uuid NOT NULL,
    stage_id             uuid NOT NULL,
    customer_id          uuid,
    lead_id              uuid,
    primary_contact_id   uuid,
    owner_employee_id    uuid,
    business_unit_id     uuid,
    branch_id            uuid,
    title                text NOT NULL,
    estimated_value      core.money NOT NULL DEFAULT 0 CHECK (estimated_value >= 0),
    currency             core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate              numeric(12,6) NOT NULL DEFAULT 1 CHECK (fx_rate > 0),
    estimated_value_gtq  core.money GENERATED ALWAYS AS (round(estimated_value * fx_rate, 2)) STORED,
    expected_close_date  date,
    service_date         date,                         -- fecha del evento o del servicio
    service_end_date     date,
    venue                text,                         -- sede, salón, finca
    location_address     text,
    guests_count         integer CHECK (guests_count IS NULL OR guests_count > 0),  -- invitados o cantidad
    status               text NOT NULL DEFAULT 'open' CHECK (status IN ('open','won','lost','cancelled')),
    stage_entered_at     timestamptz NOT NULL DEFAULT now(),
    won_at               timestamptz,
    closed_at            timestamptz,
    lost_reason          text,
    metadata             jsonb NOT NULL DEFAULT '{}'::jsonb,   -- atributos de cualquier industria
    notes                text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, pipeline_id) REFERENCES crm.pipelines (tenant_id, id),
    FOREIGN KEY (tenant_id, pipeline_id, stage_id) REFERENCES crm.pipeline_stages (tenant_id, pipeline_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, lead_id) REFERENCES crm.leads (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id, primary_contact_id) REFERENCES crm.customer_contacts (tenant_id, customer_id, id),
    FOREIGN KEY (tenant_id, owner_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    CHECK (customer_id IS NOT NULL OR lead_id IS NOT NULL),
    CHECK (currency = 'GTQ' OR fx_rate <> 1),
    CHECK (service_end_date IS NULL OR service_end_date >= service_date),
    CHECK (status <> 'lost' OR lost_reason IS NOT NULL),
    CHECK (status <> 'won' OR (customer_id IS NOT NULL AND won_at IS NOT NULL)),
    CHECK (jsonb_typeof(metadata) = 'object')
);
CREATE INDEX deals_pipeline_idx ON crm.deals (tenant_id, pipeline_id, stage_id, status);
CREATE INDEX deals_customer_idx ON crm.deals (tenant_id, customer_id);
CREATE INDEX deals_owner_idx ON crm.deals (tenant_id, owner_employee_id, status);
CREATE INDEX deals_service_idx ON crm.deals (tenant_id, service_date) WHERE service_date IS NOT NULL;
ALTER TABLE crm.leads ADD CONSTRAINT leads_converted_deal_fk FOREIGN KEY (tenant_id, converted_deal_id) REFERENCES crm.deals (tenant_id, id);

CREATE TABLE crm.deal_stage_history (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    deal_id                 uuid NOT NULL,
    pipeline_id             uuid NOT NULL,
    from_stage_id           uuid,                      -- NULL = alta del negocio
    to_stage_id             uuid NOT NULL,
    changed_at              timestamptz NOT NULL DEFAULT now(),
    days_in_previous_stage  numeric(10,2) CHECK (days_in_previous_stage IS NULL OR days_in_previous_stage >= 0),
    actor_type              text NOT NULL DEFAULT 'system',
    actor_id                text,
    process_version         text,
    notes                   text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, deal_id) REFERENCES crm.deals (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, pipeline_id, from_stage_id) REFERENCES crm.pipeline_stages (tenant_id, pipeline_id, id),
    FOREIGN KEY (tenant_id, pipeline_id, to_stage_id) REFERENCES crm.pipeline_stages (tenant_id, pipeline_id, id)
);
CREATE INDEX deal_stage_history_deal_idx ON crm.deal_stage_history (tenant_id, deal_id, changed_at);
CREATE INDEX deal_stage_history_stage_idx ON crm.deal_stage_history (tenant_id, to_stage_id);

CREATE TABLE crm.activities (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    deal_id            uuid,
    lead_id            uuid,
    customer_id        uuid,
    contact_id         uuid,
    activity_type      text NOT NULL CHECK (activity_type IN ('llamada','whatsapp','correo','reunion','degustacion','visita_tecnica','tarea','nota','otro')),
    subject            text NOT NULL,
    notes              text,
    owner_employee_id  uuid,
    due_at             timestamptz,
    completed_at       timestamptz,
    status             text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','done','cancelled')),
    outcome            text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, deal_id) REFERENCES crm.deals (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, lead_id) REFERENCES crm.leads (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, contact_id) REFERENCES crm.customer_contacts (tenant_id, id),
    FOREIGN KEY (tenant_id, owner_employee_id) REFERENCES hr.employees (tenant_id, id),
    CHECK (deal_id IS NOT NULL OR lead_id IS NOT NULL OR customer_id IS NOT NULL),
    CHECK ((status = 'done') = (completed_at IS NOT NULL))
);
CREATE INDEX activities_owner_idx ON crm.activities (tenant_id, owner_employee_id, status, due_at);
CREATE INDEX activities_deal_idx ON crm.activities (tenant_id, deal_id);

-- ---------------------------------------------------------------------------
-- 3) Cotizaciones versionadas y contratos / órdenes comerciales
-- ---------------------------------------------------------------------------
CREATE TABLE crm.quotes (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    deal_id               uuid NOT NULL,
    customer_id           uuid,
    quote_number          integer,                       -- correlativo por negocio (lo asigna la base; se comparte entre versiones)
    version               integer,                       -- 1, 2, 3... por negocio (oportunidad)
    version_label         text GENERATED ALWAYS AS ('v' || version::text) STORED,
    status                text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','sent','viewed','accepted','rejected','expired','superseded')),
    issue_date            date NOT NULL DEFAULT CURRENT_DATE,
    valid_until           date,
    currency              core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate               numeric(12,6) NOT NULL DEFAULT 1 CHECK (fx_rate > 0),
    prices_include_vat    boolean NOT NULL DEFAULT true,
    vat_rate_pct          numeric(5,2) NOT NULL DEFAULT 12 CHECK (vat_rate_pct BETWEEN 0 AND 100),
    subtotal              core.money NOT NULL DEFAULT 0,   -- suma de líneas (después de su descuento)
    discount_amount       core.money NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),  -- descuento global
    line_discount_amount  core.money NOT NULL DEFAULT 0,
    tax_amount            core.money NOT NULL DEFAULT 0,
    total                 core.money NOT NULL DEFAULT 0,
    net_amount            core.money NOT NULL DEFAULT 0,   -- total sin IVA
    estimated_cost        core.money NOT NULL DEFAULT 0,
    estimated_margin      core.money NOT NULL DEFAULT 0,   -- net_amount - estimated_cost
    terms_and_conditions  text,
    notes                 text,
    attachment_id         uuid,                          -- PDF enviado
    approval_request_id   uuid,                          -- descuento mayor al permitido por tipo de cliente
    supersedes_quote_id   uuid,
    sent_at               timestamptz,
    viewed_at             timestamptz,
    accepted_at           timestamptz,
    accepted_by_contact_id uuid,
    rejected_at           timestamptz,
    rejection_reason      text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, deal_id) REFERENCES crm.deals (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, supersedes_quote_id) REFERENCES crm.quotes (tenant_id, id),
    FOREIGN KEY (tenant_id, accepted_by_contact_id) REFERENCES crm.customer_contacts (tenant_id, id),
    UNIQUE (tenant_id, deal_id, version),
    CHECK (valid_until IS NULL OR valid_until >= issue_date),
    CHECK (status = 'draft' OR valid_until IS NOT NULL),
    CHECK (status <> 'rejected' OR rejection_reason IS NOT NULL),
    CHECK (status <> 'accepted' OR accepted_at IS NOT NULL),
    CHECK (currency = 'GTQ' OR fx_rate <> 1)
);
CREATE UNIQUE INDEX quotes_one_accepted_uq ON crm.quotes (tenant_id, deal_id) WHERE status = 'accepted';
CREATE INDEX quotes_number_idx ON crm.quotes (tenant_id, quote_number, version);
CREATE INDEX quotes_status_idx ON crm.quotes (tenant_id, status, valid_until);

CREATE TABLE crm.quote_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    quote_id            uuid NOT NULL,
    line_no             integer NOT NULL CHECK (line_no > 0),
    line_kind           text NOT NULL DEFAULT 'service' CHECK (line_kind IN ('menu_item','product','service','package','rental','fee','other')),
    menu_item_id        uuid,
    product_id          uuid,
    description         text NOT NULL,
    quantity            numeric(14,4) NOT NULL CHECK (quantity > 0),
    unit                text NOT NULL DEFAULT 'unidad',   -- 'persona','hora','evento','unidad'
    unit_price          numeric(14,4) NOT NULL CHECK (unit_price >= 0),
    discount_pct        numeric(5,2) NOT NULL DEFAULT 0 CHECK (discount_pct BETWEEN 0 AND 100),
    gross_amount        core.money GENERATED ALWAYS AS (round(quantity * unit_price, 2)) STORED,
    line_total          core.money GENERATED ALWAYS AS (round(quantity * unit_price * (1 - discount_pct / 100), 2)) STORED,
    unit_cost_estimate  numeric(14,4) NOT NULL DEFAULT 0 CHECK (unit_cost_estimate >= 0),
    line_cost_estimate  core.money GENERATED ALWAYS AS (round(quantity * unit_cost_estimate, 2)) STORED,
    is_optional         boolean NOT NULL DEFAULT false,   -- se muestra pero no suma
    notes               text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, quote_id) REFERENCES crm.quotes (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, menu_item_id) REFERENCES pos.menu_items (tenant_id, id),
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id),
    UNIQUE (tenant_id, quote_id, line_no),
    CHECK (line_kind <> 'menu_item' OR menu_item_id IS NOT NULL),
    CHECK (line_kind <> 'product' OR product_id IS NOT NULL)
);

CREATE TABLE crm.sales_orders (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    order_number          integer,                       -- correlativo por negocio
    deal_id               uuid NOT NULL,
    quote_id              uuid NOT NULL,                 -- cotización aceptada que le da origen
    customer_id           uuid NOT NULL,
    business_unit_id      uuid,
    branch_id             uuid,
    order_kind            text NOT NULL DEFAULT 'evento' CHECK (order_kind IN ('evento','proyecto','servicio','venta','suscripcion','otro')),
    title                 text NOT NULL,
    service_date          date,
    service_end_date      date,
    venue                 text,
    guests_count          integer CHECK (guests_count IS NULL OR guests_count > 0),
    currency              core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate               numeric(12,6) NOT NULL DEFAULT 1 CHECK (fx_rate > 0),
    subtotal              core.money NOT NULL DEFAULT 0,
    discount_amount       core.money NOT NULL DEFAULT 0,
    tax_amount            core.money NOT NULL DEFAULT 0,
    total                 core.money NOT NULL DEFAULT 0 CHECK (total >= 0),
    net_amount            core.money NOT NULL DEFAULT 0,
    estimated_cost        core.money NOT NULL DEFAULT 0,
    status                text NOT NULL DEFAULT 'confirmed' CHECK (status IN ('draft','confirmed','in_progress','delivered','closed','cancelled')),
    signed_at             timestamptz,
    contract_attachment_id uuid,
    revenue_account_id    uuid,                          -- ingreso (ventas de eventos, servicios…)
    advance_account_id    uuid,                          -- pasivo: anticipos de clientes
    revenue_recognized_at date,
    revenue_entry_id      uuid,                          -- póliza que pasa el anticipo a ingreso
    event_id              uuid,                          -- pos.events (bodas y eventos)
    cancel_reason         text,
    terms                 text,
    notes                 text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, deal_id) REFERENCES crm.deals (tenant_id, id),
    FOREIGN KEY (tenant_id, quote_id) REFERENCES crm.quotes (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, contract_attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, revenue_account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, advance_account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, revenue_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, event_id) REFERENCES pos.events (tenant_id, id),
    UNIQUE (tenant_id, quote_id),
    UNIQUE (tenant_id, order_number),
    CHECK (service_end_date IS NULL OR service_end_date >= service_date),
    CHECK (status <> 'cancelled' OR cancel_reason IS NOT NULL),
    CHECK (revenue_recognized_at IS NULL OR revenue_entry_id IS NOT NULL),
    CHECK (currency = 'GTQ' OR fx_rate <> 1)
);
CREATE UNIQUE INDEX sales_orders_event_uq ON crm.sales_orders (tenant_id, event_id) WHERE event_id IS NOT NULL;
CREATE INDEX sales_orders_customer_idx ON crm.sales_orders (tenant_id, customer_id, status);
CREATE INDEX sales_orders_service_idx ON crm.sales_orders (tenant_id, service_date);

-- ---------------------------------------------------------------------------
-- 4) Plan de cobros y cobros (requieren además el módulo 'fin')
-- ---------------------------------------------------------------------------
CREATE TABLE crm.payment_schedules (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sales_order_id   uuid NOT NULL,
    installment_no   integer NOT NULL CHECK (installment_no > 0),
    label            text NOT NULL,                       -- 'Anticipo de reserva (50 %)'
    milestone_kind   text NOT NULL DEFAULT 'abono' CHECK (milestone_kind IN ('anticipo','abono','saldo','hito','retencion')),
    pct_of_total     numeric(6,3) CHECK (pct_of_total IS NULL OR pct_of_total BETWEEN 0 AND 100),
    amount           core.money NOT NULL CHECK (amount > 0),
    due_date         date NOT NULL,
    amount_paid      core.money NOT NULL DEFAULT 0 CHECK (amount_paid >= 0),   -- lo mantiene la base
    status           text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','partial','paid','overdue','cancelled')),
    receivable_id    uuid,                                -- fin.receivables
    notes            text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sales_order_id) REFERENCES crm.sales_orders (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, receivable_id) REFERENCES fin.receivables (tenant_id, id),
    UNIQUE (tenant_id, sales_order_id, installment_no),
    UNIQUE (tenant_id, sales_order_id, id)
);
CREATE INDEX payment_schedules_due_idx ON crm.payment_schedules (tenant_id, status, due_date);

CREATE TABLE crm.customer_payments (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sales_order_id       uuid NOT NULL,
    customer_id          uuid NOT NULL,
    payment_schedule_id  uuid,                            -- cuota que abona (si se omite, la más antigua pendiente)
    payment_kind         text NOT NULL DEFAULT 'anticipo' CHECK (payment_kind IN ('anticipo','abono','saldo','reembolso')),
    payment_date         date NOT NULL,
    amount               core.money NOT NULL CHECK (amount > 0),   -- siempre positivo; un reembolso resta
    currency             core.currency_code NOT NULL DEFAULT 'GTQ',
    fx_rate              numeric(12,6) NOT NULL DEFAULT 1 CHECK (fx_rate > 0),
    amount_gtq           core.money NOT NULL DEFAULT 0,
    vat_amount           core.money NOT NULL DEFAULT 0 CHECK (vat_amount >= 0),   -- IVA de la factura FEL ligada
    net_amount           core.money NOT NULL DEFAULT 0,
    revenue_treatment    text CHECK (revenue_treatment IN ('advance_liability','direct_revenue')),
    payment_method_id    uuid,
    reference            text,
    status               text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','void')),
    fin_transaction_id   uuid,
    bank_movement_id     uuid,
    fel_document_id      uuid,                            -- factura de anticipo o final emitida
    journal_entry_id     uuid,
    attachment_id        uuid,
    approval_request_id  uuid,                            -- obligatoria para reembolsos
    void_reason          text,
    notes                text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sales_order_id) REFERENCES crm.sales_orders (tenant_id, id),
    FOREIGN KEY (tenant_id, sales_order_id, payment_schedule_id) REFERENCES crm.payment_schedules (tenant_id, sales_order_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, payment_method_id) REFERENCES core.payment_methods (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, bank_movement_id) REFERENCES bank.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    CHECK (currency = 'GTQ' OR fx_rate <> 1),
    CHECK (status <> 'confirmed' OR fin_transaction_id IS NOT NULL OR bank_movement_id IS NOT NULL),
    CHECK (status <> 'void' OR void_reason IS NOT NULL),
    CHECK (payment_kind <> 'reembolso' OR approval_request_id IS NOT NULL),
    CHECK (vat_amount <= amount_gtq)
);
CREATE UNIQUE INDEX customer_payments_txn_uq ON crm.customer_payments (tenant_id, fin_transaction_id) WHERE fin_transaction_id IS NOT NULL AND status <> 'void';
CREATE UNIQUE INDEX customer_payments_bank_uq ON crm.customer_payments (tenant_id, bank_movement_id) WHERE bank_movement_id IS NOT NULL AND status <> 'void';
CREATE INDEX customer_payments_order_idx ON crm.customer_payments (tenant_id, sales_order_id, status);
CREATE INDEX customer_payments_fel_idx ON crm.customer_payments (tenant_id, fel_document_id) WHERE fel_document_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 5) Ejecución: eventos o proyectos, personal asignado y costos directos
-- ---------------------------------------------------------------------------
CREATE TABLE crm.engagements (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sales_order_id       uuid NOT NULL,
    deal_id              uuid,
    customer_id          uuid NOT NULL,
    engagement_kind      text NOT NULL DEFAULT 'evento' CHECK (engagement_kind IN ('evento','proyecto','servicio','instalacion','otro')),
    name                 text NOT NULL,
    branch_id            uuid,
    business_unit_id     uuid,
    service_date         date NOT NULL,
    start_at             timestamptz,
    end_at               timestamptz,
    venue                text,
    address              text,
    guests_count         integer CHECK (guests_count IS NULL OR guests_count > 0),
    manager_employee_id  uuid,                           -- responsable / capitán del evento
    coordinator_contact_id uuid,                         -- wedding planner o contacto del cliente
    event_id             uuid,                           -- pos.events (1:1)
    budget_revenue       core.money NOT NULL DEFAULT 0,  -- ingreso sin IVA del contrato
    budget_cost          core.money NOT NULL DEFAULT 0 CHECK (budget_cost >= 0),
    status               text NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','confirmed','in_progress','completed','closed','cancelled')),
    completed_at         timestamptz,
    closed_at            timestamptz,
    notes                text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sales_order_id) REFERENCES crm.sales_orders (tenant_id, id),
    FOREIGN KEY (tenant_id, deal_id) REFERENCES crm.deals (tenant_id, id),
    FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customers (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    FOREIGN KEY (tenant_id, business_unit_id) REFERENCES core.business_units (tenant_id, id),
    FOREIGN KEY (tenant_id, manager_employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, coordinator_contact_id) REFERENCES crm.customer_contacts (tenant_id, id),
    FOREIGN KEY (tenant_id, event_id) REFERENCES pos.events (tenant_id, id),
    UNIQUE (tenant_id, sales_order_id),
    CHECK (end_at IS NULL OR start_at IS NULL OR end_at > start_at),
    CHECK (status NOT IN ('completed','closed') OR completed_at IS NOT NULL),
    CHECK (status <> 'closed' OR closed_at IS NOT NULL)
);
CREATE UNIQUE INDEX engagements_event_uq ON crm.engagements (tenant_id, event_id) WHERE event_id IS NOT NULL;
CREATE INDEX engagements_date_idx ON crm.engagements (tenant_id, service_date, status);

CREATE TABLE crm.engagement_staff (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    engagement_id        uuid NOT NULL,
    employee_id          uuid,                           -- personal interno
    supplier_id          uuid,                           -- freelancer o proveedor de personal
    staff_role           text NOT NULL CHECK (staff_role IN ('bartender','mesero','chofer','montaje','cocina','coordinador','seguridad','dj','fotografo','ayudante','otro')),
    shift_start          timestamptz,
    shift_end            timestamptz,
    rate_type            text NOT NULL DEFAULT 'por_evento' CHECK (rate_type IN ('por_evento','por_hora','por_dia')),
    agreed_rate          core.money NOT NULL CHECK (agreed_rate >= 0),
    units                numeric(8,2) NOT NULL DEFAULT 1 CHECK (units > 0),   -- horas o días según la tarifa
    base_amount          core.money GENERATED ALWAYS AS (round(agreed_rate * units, 2)) STORED,
    bonus_amount         core.money NOT NULL DEFAULT 0 CHECK (bonus_amount >= 0),
    tip_amount           core.money NOT NULL DEFAULT 0 CHECK (tip_amount >= 0),
    viaticos_transport   core.money NOT NULL DEFAULT 0 CHECK (viaticos_transport >= 0),
    viaticos_food        core.money NOT NULL DEFAULT 0 CHECK (viaticos_food >= 0),
    viaticos_lodging     core.money NOT NULL DEFAULT 0 CHECK (viaticos_lodging >= 0),
    viaticos_other       core.money NOT NULL DEFAULT 0 CHECK (viaticos_other >= 0),
    viaticos_total       core.money GENERATED ALWAYS AS (viaticos_transport + viaticos_food + viaticos_lodging + viaticos_other) STORED,
    labor_amount         core.money GENERATED ALWAYS AS (round(agreed_rate * units, 2) + bonus_amount + tip_amount) STORED,
    total_amount         core.money GENERATED ALWAYS AS (round(agreed_rate * units, 2) + bonus_amount + tip_amount
                                                         + viaticos_transport + viaticos_food + viaticos_lodging + viaticos_other) STORED,
    payout_method        text NOT NULL DEFAULT 'efectivo' CHECK (payout_method IN ('planilla','efectivo','transferencia','factura_proveedor')),
    payment_status       text NOT NULL DEFAULT 'pending' CHECK (payment_status IN ('pending','approved','paid','cancelled')),
    approval_request_id  uuid,
    approved_at          timestamptz,
    paid_at              timestamptz,
    payroll_run_id       uuid,
    fin_transaction_id   uuid,
    bill_id              uuid,
    journal_entry_id     uuid,
    notes                text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, engagement_id) REFERENCES crm.engagements (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, employee_id) REFERENCES hr.employees (tenant_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, approval_request_id) REFERENCES platform.approval_requests (tenant_id, id),
    FOREIGN KEY (tenant_id, payroll_run_id) REFERENCES hr.payroll_runs (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, bill_id) REFERENCES fin.bills (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    UNIQUE (tenant_id, engagement_id, id),
    CHECK ((employee_id IS NULL) <> (supplier_id IS NULL)),
    CHECK (shift_end IS NULL OR shift_start IS NULL OR shift_end > shift_start),
    CHECK (payout_method <> 'planilla' OR employee_id IS NOT NULL),
    CHECK (payout_method <> 'factura_proveedor' OR supplier_id IS NOT NULL),
    CHECK (payment_status NOT IN ('approved','paid') OR (approval_request_id IS NOT NULL AND approved_at IS NOT NULL)),
    CHECK (payment_status <> 'paid' OR (paid_at IS NOT NULL AND CASE payout_method
             WHEN 'planilla' THEN payroll_run_id IS NOT NULL
             WHEN 'factura_proveedor' THEN bill_id IS NOT NULL
             ELSE fin_transaction_id IS NOT NULL END))
);
CREATE INDEX engagement_staff_emp_idx ON crm.engagement_staff (tenant_id, employee_id, payment_status);
CREATE INDEX engagement_staff_supplier_idx ON crm.engagement_staff (tenant_id, supplier_id) WHERE supplier_id IS NOT NULL;

CREATE TABLE crm.engagement_expenses (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    engagement_id        uuid NOT NULL,
    staff_assignment_id  uuid,                           -- viático ligado a una persona asignada
    expense_kind         text NOT NULL CHECK (expense_kind IN ('viaticos','transporte','insumos','alquiler','montaje','comision','otro')),
    source_kind          text NOT NULL DEFAULT 'compra_directa' CHECK (source_kind IN ('compra_directa','caja_chica','factura_proveedor','inventario','reembolso_empleado')),
    description          text NOT NULL,
    expense_date         date NOT NULL,
    supplier_id          uuid,
    amount               core.money NOT NULL CHECK (amount >= 0),      -- total pagado (con IVA si hay factura)
    vat_amount           core.money NOT NULL DEFAULT 0 CHECK (vat_amount >= 0),  -- IVA crédito fiscal recuperable
    net_amount           core.money GENERATED ALWAYS AS (amount - vat_amount) STORED,
    account_id           uuid,                           -- cuenta de costo o gasto (fin.accounts)
    is_billable_to_customer boolean NOT NULL DEFAULT false,
    status               text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','approved','paid','cancelled')),
    fel_document_id      uuid,                           -- factura recibida
    fin_transaction_id   uuid,
    petty_cash_voucher_id uuid,
    bill_id              uuid,
    inv_movement_id      uuid,                           -- salida de inventario (licor, cristalería, hielo…)
    journal_entry_id     uuid,
    attachment_id        uuid,
    notes                text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, engagement_id) REFERENCES crm.engagements (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, engagement_id, staff_assignment_id) REFERENCES crm.engagement_staff (tenant_id, engagement_id, id),
    FOREIGN KEY (tenant_id, supplier_id) REFERENCES core.suppliers (tenant_id, id),
    FOREIGN KEY (tenant_id, account_id) REFERENCES fin.accounts (tenant_id, id),
    FOREIGN KEY (tenant_id, fel_document_id) REFERENCES fel.documents (tenant_id, id),
    FOREIGN KEY (tenant_id, fin_transaction_id) REFERENCES fin.transactions (tenant_id, id),
    FOREIGN KEY (tenant_id, petty_cash_voucher_id) REFERENCES fin.petty_cash_vouchers (tenant_id, id),
    FOREIGN KEY (tenant_id, bill_id) REFERENCES fin.bills (tenant_id, id),
    FOREIGN KEY (tenant_id, inv_movement_id) REFERENCES inv.movements (tenant_id, id),
    FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES acct.journal_entries (tenant_id, id),
    FOREIGN KEY (tenant_id, attachment_id) REFERENCES core.attachments (tenant_id, id),
    CHECK (vat_amount <= amount),
    CHECK (vat_amount = 0 OR fel_document_id IS NOT NULL),
    CHECK (source_kind <> 'caja_chica' OR petty_cash_voucher_id IS NOT NULL),
    CHECK (source_kind <> 'factura_proveedor' OR bill_id IS NOT NULL),
    CHECK (source_kind <> 'inventario' OR inv_movement_id IS NOT NULL),
    CHECK (status <> 'paid' OR source_kind NOT IN ('compra_directa','reembolso_empleado') OR fin_transaction_id IS NOT NULL)
);
CREATE INDEX engagement_expenses_eng_idx ON crm.engagement_expenses (tenant_id, engagement_id, expense_kind);
CREATE UNIQUE INDEX engagement_expenses_inv_uq ON crm.engagement_expenses (tenant_id, inv_movement_id) WHERE inv_movement_id IS NOT NULL;
CREATE UNIQUE INDEX engagement_expenses_voucher_uq ON crm.engagement_expenses (tenant_id, petty_cash_voucher_id) WHERE petty_cash_voucher_id IS NOT NULL;

-- Dinero dentro del CRM: además de 'crm' exige el módulo 'fin' (un agente público nunca lo tiene)
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['payment_schedules','customer_payments','engagement_staff','engagement_expenses'] LOOP
    EXECUTE format($p$CREATE POLICY finance_gate ON crm.%I AS RESTRICTIVE
                     USING (platform.has_module_access('fin'))
                     WITH CHECK (platform.has_module_access('fin'))$p$, t);
  END LOOP;
END $$;

-- =============================================================================
-- Lógica del CRM
-- =============================================================================

-- ---- Prospectos ------------------------------------------------------------
CREATE OR REPLACE FUNCTION crm.fn_lead_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' AND NEW.status = 'converted' THEN
    RAISE EXCEPTION 'Un prospecto se convierte con crm.convert_lead(), no se crea convertido' USING ERRCODE = 'CR001';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'converted' AND (NEW.status, NEW.converted_customer_id, NEW.converted_deal_id, NEW.converted_at, NEW.full_name, NEW.customer_type_id)
         IS DISTINCT FROM (OLD.status, OLD.converted_customer_id, OLD.converted_deal_id, OLD.converted_at, OLD.full_name, OLD.customer_type_id) THEN
      RAISE EXCEPTION 'El prospecto ya se convirtió en cliente: es historial' USING ERRCODE = 'CR003';
    END IF;
    IF NEW.status = 'converted' AND OLD.status <> 'converted' AND OLD.status <> 'qualified' THEN
      RAISE EXCEPTION 'Solo un prospecto calificado se convierte (estado actual: %)', OLD.status USING ERRCODE = 'CR001';
    END IF;
  END IF;
  IF NEW.status IN ('contacted','qualified') AND NEW.first_contact_at IS NULL THEN NEW.first_contact_at := now(); END IF;
  IF NEW.status = 'qualified' AND NEW.qualified_at IS NULL THEN NEW.qualified_at := now(); END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_lead_guard BEFORE INSERT OR UPDATE ON crm.leads FOR EACH ROW EXECUTE FUNCTION crm.fn_lead_guard();

-- Convierte un prospecto calificado: crea (o usa) el cliente, su contacto principal y el negocio
-- en la primera etapa abierta del flujo. Devuelve el negocio (deal).
CREATE OR REPLACE FUNCTION crm.convert_lead(p_lead_id uuid, p_pipeline_id uuid DEFAULT NULL, p_customer_id uuid DEFAULT NULL,
                                            p_title text DEFAULT NULL, p_contact_role text DEFAULT 'principal')
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE
  l crm.leads%ROWTYPE; ct crm.customer_types%ROWTYPE;
  v_cust uuid := p_customer_id; v_contact uuid; v_pipe uuid; v_stage uuid; v_deal uuid;
BEGIN
  SELECT * INTO l FROM crm.leads WHERE tenant_id = platform.current_tenant_id() AND id = p_lead_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prospecto inexistente' USING ERRCODE = 'CR001'; END IF;
  IF l.status <> 'qualified' THEN
    RAISE EXCEPTION 'Solo un prospecto calificado se convierte (estado actual: %)', l.status USING ERRCODE = 'CR001';
  END IF;
  SELECT * INTO ct FROM crm.customer_types WHERE tenant_id = l.tenant_id AND id = l.customer_type_id;
  IF v_cust IS NULL THEN
    INSERT INTO core.customers (tenant_id, name, nit, customer_type, contact_name, phone, email, customer_type_id, source_lead_id,
                                assigned_employee_id, lifecycle_stage, credit_limit, payment_terms_days)
    VALUES (l.tenant_id, COALESCE(l.company_name, l.full_name), l.nit,
            CASE WHEN l.company_name IS NOT NULL THEN 'corporate' ELSE 'consumer' END,
            l.full_name, COALESCE(l.phone, l.whatsapp), l.email, l.customer_type_id, l.id, l.owner_employee_id, 'prospect',
            COALESCE(ct.default_credit_limit, 0), COALESCE(ct.default_payment_terms_days, 0))
    RETURNING id INTO v_cust;
  END IF;
  SELECT id INTO v_contact FROM crm.customer_contacts WHERE tenant_id = l.tenant_id AND customer_id = v_cust AND is_primary AND is_active;
  IF v_contact IS NULL THEN
    INSERT INTO crm.customer_contacts (tenant_id, customer_id, full_name, contact_role, phone, whatsapp, email, is_primary, is_billing)
    VALUES (l.tenant_id, v_cust, l.full_name, p_contact_role, l.phone, l.whatsapp, l.email, true, true)
    RETURNING id INTO v_contact;
  END IF;
  v_pipe := COALESCE(p_pipeline_id, ct.default_pipeline_id);
  SELECT s.id INTO v_stage FROM crm.pipeline_stages s
   WHERE s.tenant_id = l.tenant_id AND s.pipeline_id = v_pipe AND s.stage_kind = 'open' AND s.is_active
   ORDER BY s.sort_order LIMIT 1;
  IF v_stage IS NULL THEN
    RAISE EXCEPTION 'No hay flujo de venta con etapas abiertas para convertir el prospecto' USING ERRCODE = 'CR004';
  END IF;
  INSERT INTO crm.deals (tenant_id, pipeline_id, stage_id, customer_id, lead_id, primary_contact_id, owner_employee_id,
                         business_unit_id, branch_id, title, estimated_value, currency, service_date, guests_count, metadata)
  VALUES (l.tenant_id, v_pipe, v_stage, v_cust, l.id, v_contact, l.owner_employee_id, l.business_unit_id, l.branch_id,
          COALESCE(p_title, COALESCE(l.interest, 'Oportunidad') || ' – ' || COALESCE(l.company_name, l.full_name)),
          COALESCE(l.estimated_budget, 0), l.currency, l.expected_date, l.guests_estimate, l.metadata)
  RETURNING id INTO v_deal;
  UPDATE crm.leads SET status = 'converted', converted_customer_id = v_cust, converted_deal_id = v_deal, converted_at = now()
   WHERE tenant_id = l.tenant_id AND id = l.id;
  RETURN v_deal;
END $$;

-- ---- Negocios: el estado sale de la etapa; cada cambio de etapa queda en el historial ----
CREATE OR REPLACE FUNCTION crm.fn_deal_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE s crm.pipeline_stages%ROWTYPE;
BEGIN
  SELECT * INTO s FROM crm.pipeline_stages WHERE tenant_id = NEW.tenant_id AND id = NEW.stage_id AND pipeline_id = NEW.pipeline_id;
  IF TG_OP = 'INSERT' THEN
    IF NEW.status = 'cancelled' THEN RAISE EXCEPTION 'Un negocio no nace cancelado' USING ERRCODE = 'CR003'; END IF;
  ELSE
    IF NEW.pipeline_id <> OLD.pipeline_id THEN
      RAISE EXCEPTION 'Un negocio no cambia de flujo de venta; cree uno nuevo' USING ERRCODE = 'CR004';
    END IF;
    IF OLD.status = 'cancelled' AND (NEW.status, NEW.stage_id) IS DISTINCT FROM (OLD.status, OLD.stage_id) THEN
      RAISE EXCEPTION 'Un negocio cancelado es historial' USING ERRCODE = 'CR003';
    END IF;
    IF OLD.status = 'won' AND NEW.stage_id <> OLD.stage_id THEN
      RAISE EXCEPTION 'Un negocio ganado no regresa en el embudo (cancélelo si el contrato se cae)' USING ERRCODE = 'CR003';
    END IF;
    IF NEW.stage_id = OLD.stage_id THEN
      IF NEW.status <> OLD.status AND NEW.status <> 'cancelled' THEN
        RAISE EXCEPTION 'El estado del negocio sale de su etapa: mueva la etapa' USING ERRCODE = 'CR004';
      END IF;
      IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN NEW.closed_at := now(); END IF;
      RETURN NEW;
    END IF;
    IF NEW.stage_entered_at IS NOT DISTINCT FROM OLD.stage_entered_at THEN NEW.stage_entered_at := GREATEST(now(), OLD.stage_entered_at); END IF;
    IF NEW.stage_entered_at < OLD.stage_entered_at THEN
      RAISE EXCEPTION 'La fecha de cambio de etapa no puede ser anterior a la etapa actual' USING ERRCODE = 'CR004';
    END IF;
  END IF;
  IF s.id IS NULL THEN RETURN NEW; END IF;   -- la FK compuesta rechaza una etapa de otro flujo
  IF s.stage_kind = 'won' THEN
    IF NEW.customer_id IS NULL THEN
      RAISE EXCEPTION 'Un negocio ganado necesita un cliente (convierta el prospecto)' USING ERRCODE = 'CR004';
    END IF;
    NEW.status := 'won'; NEW.won_at := COALESCE(NEW.won_at, NEW.stage_entered_at); NEW.closed_at := NEW.stage_entered_at;
  ELSIF s.stage_kind = 'lost' THEN
    NEW.status := 'lost'; NEW.closed_at := NEW.stage_entered_at; NEW.won_at := NULL;
  ELSE
    NEW.status := 'open'; NEW.closed_at := NULL; NEW.won_at := NULL;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_deal_guard BEFORE INSERT OR UPDATE ON crm.deals FOR EACH ROW EXECUTE FUNCTION crm.fn_deal_guard();

CREATE OR REPLACE FUNCTION crm.fn_deal_history()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' OR NEW.stage_id <> OLD.stage_id THEN
    INSERT INTO crm.deal_stage_history (tenant_id, deal_id, pipeline_id, from_stage_id, to_stage_id, changed_at,
                                        days_in_previous_stage, actor_type, actor_id, process_version)
    VALUES (NEW.tenant_id, NEW.id, NEW.pipeline_id, CASE WHEN TG_OP = 'UPDATE' THEN OLD.stage_id END, NEW.stage_id, NEW.stage_entered_at,
            CASE WHEN TG_OP = 'UPDATE' THEN round(extract(epoch FROM NEW.stage_entered_at - OLD.stage_entered_at) / 86400.0, 2) END,
            COALESCE(NULLIF(current_setting('app.actor_type', true), ''), 'system'),
            NULLIF(current_setting('app.actor_id', true), ''), NULLIF(current_setting('app.process_version', true), ''));
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_deal_history AFTER INSERT OR UPDATE OF stage_id ON crm.deals FOR EACH ROW EXECUTE FUNCTION crm.fn_deal_history();

CREATE OR REPLACE FUNCTION crm.fn_immutable_history()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'El historial de etapas es inmutable' USING ERRCODE = 'CR003';
END $$;
CREATE TRIGGER trg_deal_stage_history_immutable BEFORE UPDATE OR DELETE ON crm.deal_stage_history
  FOR EACH ROW EXECUTE FUNCTION crm.fn_immutable_history();

-- ---- Cotizaciones ----------------------------------------------------------
CREATE OR REPLACE FUNCTION crm.fn_quote_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  d crm.deals%ROWTYPE; v_after numeric; v_gross numeric; v_sub numeric; v_cost numeric; v_lines integer;
  v_max numeric; v_disc_pct numeric;
  v_fixed text[] := ARRAY['updated_at','version_label','status','sent_at','viewed_at','accepted_at','accepted_by_contact_id',
                          'rejected_at','rejection_reason','attachment_id','approval_request_id'];
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Solo se borra una cotización en borrador' USING ERRCODE = 'CR003'; END IF;
    RETURN OLD;
  END IF;
  SELECT * INTO d FROM crm.deals WHERE tenant_id = NEW.tenant_id AND id = NEW.deal_id FOR UPDATE;
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'draft' THEN RAISE EXCEPTION 'Una cotización nace en borrador' USING ERRCODE = 'CR003'; END IF;
    IF d.status IN ('lost','cancelled') THEN
      RAISE EXCEPTION 'El negocio está % : no se cotiza', d.status USING ERRCODE = 'CR005';
    END IF;
    NEW.customer_id := COALESCE(NEW.customer_id, d.customer_id);
    SELECT COALESCE(max(q.version), 0) + 1, max(q.quote_number) INTO NEW.version, NEW.quote_number
      FROM crm.quotes q WHERE q.tenant_id = NEW.tenant_id AND q.deal_id = NEW.deal_id;
    IF NEW.quote_number IS NULL THEN
      SELECT COALESCE(max(q.quote_number), 0) + 1 INTO NEW.quote_number FROM crm.quotes q WHERE q.tenant_id = NEW.tenant_id;
    END IF;
    SELECT q.id INTO NEW.supersedes_quote_id FROM crm.quotes q
     WHERE q.tenant_id = NEW.tenant_id AND q.deal_id = NEW.deal_id ORDER BY q.version DESC LIMIT 1;
  ELSE
    IF OLD.status IN ('rejected','expired','superseded','accepted')
       AND (to_jsonb(NEW) - ARRAY['updated_at','version_label','attachment_id']) <> (to_jsonb(OLD) - ARRAY['updated_at','version_label','attachment_id']) THEN
      RAISE EXCEPTION 'La cotización % (v%) está % : no cambia; cree una nueva versión', OLD.quote_number, OLD.version, OLD.status
        USING ERRCODE = 'CR003';
    END IF;
    IF OLD.status <> 'draft' AND (to_jsonb(NEW) - v_fixed) <> (to_jsonb(OLD) - v_fixed) THEN
      RAISE EXCEPTION 'Una cotización enviada no se edita: cree la versión siguiente' USING ERRCODE = 'CR003';
    END IF;
  END IF;

  -- Totales (solo en borrador): IVA incluido en el precio (práctica en Guatemala) o agregado
  IF NEW.status = 'draft' OR (TG_OP = 'UPDATE' AND OLD.status = 'draft') THEN
    SELECT count(*), COALESCE(sum(gross_amount), 0), COALESCE(sum(line_total), 0), COALESCE(sum(line_cost_estimate), 0)
      INTO v_lines, v_gross, v_sub, v_cost
      FROM crm.quote_lines WHERE tenant_id = NEW.tenant_id AND quote_id = NEW.id AND NOT is_optional;
    v_after := v_sub - NEW.discount_amount;
    IF v_after < 0 THEN RAISE EXCEPTION 'El descuento global supera el subtotal' USING ERRCODE = 'CR005'; END IF;
    NEW.subtotal := v_sub; NEW.line_discount_amount := v_gross - v_sub; NEW.estimated_cost := v_cost;
    IF NEW.prices_include_vat THEN
      NEW.total := v_after; NEW.net_amount := round(v_after / (1 + NEW.vat_rate_pct / 100), 2); NEW.tax_amount := NEW.total - NEW.net_amount;
    ELSE
      NEW.net_amount := v_after; NEW.tax_amount := round(v_after * NEW.vat_rate_pct / 100, 2); NEW.total := NEW.net_amount + NEW.tax_amount;
    END IF;
    NEW.estimated_margin := NEW.net_amount - NEW.estimated_cost;
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.status <> OLD.status THEN
    IF OLD.status = 'draft' AND NEW.status = 'sent' THEN
      IF v_lines = 0 OR NEW.total <= 0 THEN
        RAISE EXCEPTION 'No se envía una cotización sin líneas ni total' USING ERRCODE = 'CR005';
      END IF;
      IF NEW.valid_until IS NULL THEN RAISE EXCEPTION 'La cotización necesita vigencia (valid_until)' USING ERRCODE = 'CR005'; END IF;
      SELECT t.max_discount_pct INTO v_max FROM core.customers c JOIN crm.customer_types t ON t.tenant_id = c.tenant_id AND t.id = c.customer_type_id
       WHERE c.tenant_id = NEW.tenant_id AND c.id = NEW.customer_id;
      v_disc_pct := CASE WHEN v_gross > 0 THEN round((v_gross - v_sub + NEW.discount_amount) / v_gross * 100, 2) ELSE 0 END;
      IF v_max IS NOT NULL AND v_disc_pct > v_max THEN
        PERFORM crm.assert_human_approval(NEW.tenant_id, NEW.approval_request_id,
                  format('Un descuento de %s %% (máximo %s %% para el tipo de cliente)', v_disc_pct, v_max));
      END IF;
      NEW.sent_at := COALESCE(NEW.sent_at, now());
    ELSIF OLD.status = 'sent' AND NEW.status = 'viewed' THEN
      NEW.viewed_at := COALESCE(NEW.viewed_at, now());
    ELSIF OLD.status IN ('sent','viewed') AND NEW.status = 'accepted' THEN
      NEW.accepted_at := COALESCE(NEW.accepted_at, now());
      IF NEW.accepted_at::date > NEW.valid_until THEN
        RAISE EXCEPTION 'La cotización venció el % : emita una nueva versión', NEW.valid_until USING ERRCODE = 'CR005';
      END IF;
      IF d.status <> 'open' THEN RAISE EXCEPTION 'El negocio no está abierto (%)', d.status USING ERRCODE = 'CR005'; END IF;
    ELSIF OLD.status IN ('sent','viewed') AND NEW.status = 'rejected' THEN
      NEW.rejected_at := COALESCE(NEW.rejected_at, now());
    ELSIF OLD.status IN ('sent','viewed') AND NEW.status = 'expired' THEN
      NULL;
    ELSIF OLD.status IN ('draft','sent','viewed') AND NEW.status = 'superseded' THEN
      NULL;
    ELSE
      RAISE EXCEPTION 'Cambio de estado de cotización no permitido: % → %', OLD.status, NEW.status USING ERRCODE = 'CR003';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_quote_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.quotes FOR EACH ROW EXECUTE FUNCTION crm.fn_quote_guard();

-- Una versión nueva reemplaza a las anteriores abiertas
CREATE OR REPLACE FUNCTION crm.fn_quote_after_insert()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  UPDATE crm.quotes SET status = 'superseded'
   WHERE tenant_id = NEW.tenant_id AND deal_id = NEW.deal_id AND id <> NEW.id AND status IN ('draft','sent','viewed');
  RETURN NULL;
END $$;
CREATE TRIGGER trg_quote_after_insert AFTER INSERT ON crm.quotes FOR EACH ROW EXECUTE FUNCTION crm.fn_quote_after_insert();

CREATE OR REPLACE FUNCTION crm.fn_quote_line_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_status text; v_quote uuid := CASE WHEN TG_OP = 'DELETE' THEN OLD.quote_id ELSE NEW.quote_id END;
        v_t uuid := CASE WHEN TG_OP = 'DELETE' THEN OLD.tenant_id ELSE NEW.tenant_id END;
BEGIN
  SELECT status INTO v_status FROM crm.quotes WHERE tenant_id = v_t AND id = v_quote;
  IF v_status IS NOT NULL AND v_status <> 'draft' THEN
    RAISE EXCEPTION 'Las líneas de una cotización % no cambian: cree una nueva versión', v_status USING ERRCODE = 'CR003';
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.quote_id <> OLD.quote_id THEN
    RAISE EXCEPTION 'Una línea no cambia de cotización' USING ERRCODE = 'CR003';
  END IF;
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END $$;
CREATE TRIGGER trg_quote_line_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.quote_lines FOR EACH ROW EXECUTE FUNCTION crm.fn_quote_line_guard();

CREATE OR REPLACE FUNCTION crm.fn_quote_line_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  -- recalcula los totales en el guard de la cotización (solo borradores)
  UPDATE crm.quotes SET updated_at = now()
   WHERE tenant_id = COALESCE(NEW.tenant_id, OLD.tenant_id) AND id = COALESCE(NEW.quote_id, OLD.quote_id) AND status = 'draft';
  RETURN NULL;
END $$;
CREATE TRIGGER trg_quote_line_after AFTER INSERT OR UPDATE OR DELETE ON crm.quote_lines FOR EACH ROW EXECUTE FUNCTION crm.fn_quote_line_after();

-- Copia una cotización como versión nueva (para negociar cambios sin tocar la enviada)
CREATE OR REPLACE FUNCTION crm.new_quote_version(p_quote_id uuid, p_valid_until date DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE q crm.quotes%ROWTYPE; v_new uuid;
BEGIN
  SELECT * INTO q FROM crm.quotes WHERE tenant_id = platform.current_tenant_id() AND id = p_quote_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cotización inexistente' USING ERRCODE = 'CR005'; END IF;
  INSERT INTO crm.quotes (tenant_id, deal_id, customer_id, issue_date, valid_until, currency, fx_rate, prices_include_vat,
                          vat_rate_pct, discount_amount, terms_and_conditions, notes)
  VALUES (q.tenant_id, q.deal_id, q.customer_id, CURRENT_DATE, COALESCE(p_valid_until, q.valid_until), q.currency, q.fx_rate,
          q.prices_include_vat, q.vat_rate_pct, q.discount_amount, q.terms_and_conditions, q.notes)
  RETURNING id INTO v_new;
  INSERT INTO crm.quote_lines (tenant_id, quote_id, line_no, line_kind, menu_item_id, product_id, description, quantity, unit,
                               unit_price, discount_pct, unit_cost_estimate, is_optional, notes)
  SELECT tenant_id, v_new, line_no, line_kind, menu_item_id, product_id, description, quantity, unit, unit_price, discount_pct,
         unit_cost_estimate, is_optional, notes
    FROM crm.quote_lines WHERE tenant_id = q.tenant_id AND quote_id = q.id;
  RETURN v_new;
END $$;

CREATE OR REPLACE FUNCTION crm.expire_quotes(p_as_of date DEFAULT CURRENT_DATE)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  UPDATE crm.quotes SET status = 'expired'
   WHERE tenant_id = platform.current_tenant_id() AND status IN ('sent','viewed') AND valid_until < p_as_of;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- ---- Contratos / órdenes comerciales --------------------------------------
CREATE OR REPLACE FUNCTION crm.fn_sales_order_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE q crm.quotes%ROWTYPE; d crm.deals%ROWTYPE; v_collected numeric;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Un contrato confirmado no se borra: se cancela' USING ERRCODE = 'CR003'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'INSERT' THEN
    SELECT * INTO q FROM crm.quotes WHERE tenant_id = NEW.tenant_id AND id = NEW.quote_id;
    IF q.id IS NULL OR q.status <> 'accepted' THEN
      RAISE EXCEPTION 'El contrato nace de una cotización aceptada (estado: %)', COALESCE(q.status, 'inexistente') USING ERRCODE = 'CR006';
    END IF;
    IF NEW.deal_id IS NULL THEN NEW.deal_id := q.deal_id; END IF;
    IF NEW.deal_id <> q.deal_id THEN
      RAISE EXCEPTION 'La cotización pertenece a otro negocio' USING ERRCODE = 'CR006';
    END IF;
    SELECT * INTO d FROM crm.deals WHERE tenant_id = NEW.tenant_id AND id = NEW.deal_id;
    NEW.customer_id := COALESCE(q.customer_id, d.customer_id);
    IF NEW.customer_id IS NULL THEN RAISE EXCEPTION 'El contrato necesita un cliente' USING ERRCODE = 'CR006'; END IF;
    NEW.currency := q.currency; NEW.fx_rate := q.fx_rate;
    NEW.subtotal := q.subtotal; NEW.discount_amount := q.discount_amount; NEW.tax_amount := q.tax_amount;
    NEW.total := q.total; NEW.net_amount := q.net_amount; NEW.estimated_cost := q.estimated_cost;
    NEW.title := COALESCE(NEW.title, d.title);
    NEW.service_date := COALESCE(NEW.service_date, d.service_date);
    NEW.service_end_date := COALESCE(NEW.service_end_date, d.service_end_date);
    NEW.venue := COALESCE(NEW.venue, d.venue);
    NEW.guests_count := COALESCE(NEW.guests_count, d.guests_count);
    NEW.business_unit_id := COALESCE(NEW.business_unit_id, d.business_unit_id);
    NEW.branch_id := COALESCE(NEW.branch_id, d.branch_id);
    IF NEW.status <> 'draft' THEN NEW.signed_at := COALESCE(NEW.signed_at, now()); END IF;
    SELECT COALESCE(max(order_number), 0) + 1 INTO NEW.order_number FROM crm.sales_orders WHERE tenant_id = NEW.tenant_id;
    RETURN NEW;
  END IF;
  -- UPDATE
  IF (NEW.deal_id, NEW.quote_id, NEW.customer_id, NEW.currency, NEW.fx_rate, NEW.subtotal, NEW.discount_amount, NEW.tax_amount,
      NEW.total, NEW.net_amount, NEW.order_number)
     IS DISTINCT FROM (OLD.deal_id, OLD.quote_id, OLD.customer_id, OLD.currency, OLD.fx_rate, OLD.subtotal, OLD.discount_amount,
      OLD.tax_amount, OLD.total, OLD.net_amount, OLD.order_number) THEN
    RAISE EXCEPTION 'Los montos y partes del contrato vienen de la cotización aceptada: para cambiarlos, nueva versión y contrato' USING ERRCODE = 'CR003';
  END IF;
  IF OLD.status IN ('cancelled','closed') AND NEW.status <> OLD.status THEN
    RAISE EXCEPTION 'Un contrato % no cambia de estado', OLD.status USING ERRCODE = 'CR003';
  END IF;
  IF (NEW.revenue_recognized_at, NEW.revenue_entry_id) IS DISTINCT FROM (OLD.revenue_recognized_at, OLD.revenue_entry_id)
     AND OLD.revenue_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'El ingreso ya se reconoció (póliza ligada): se corrige con reversión' USING ERRCODE = 'CR003';
  END IF;
  IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
    SELECT COALESCE(sum(CASE WHEN payment_kind = 'reembolso' THEN -amount_gtq ELSE amount_gtq END), 0) INTO v_collected
      FROM crm.customer_payments WHERE tenant_id = NEW.tenant_id AND sales_order_id = NEW.id AND status = 'confirmed';
    IF v_collected > 0 THEN
      RAISE EXCEPTION 'El contrato tiene Q% cobrados: registre el reembolso (o la penalidad) antes de cancelar', v_collected USING ERRCODE = 'CR006';
    END IF;
  END IF;
  IF NEW.status IN ('confirmed','in_progress','delivered') THEN NEW.signed_at := COALESCE(NEW.signed_at, now()); END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_sales_order_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.sales_orders FOR EACH ROW EXECUTE FUNCTION crm.fn_sales_order_guard();

-- Al nacer el contrato el negocio pasa a la etapa ganada y el cliente queda activo (o recurrente)
CREATE OR REPLACE FUNCTION crm.fn_sales_order_after_insert()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d crm.deals%ROWTYPE; v_won uuid; v_orders integer;
BEGIN
  SELECT * INTO d FROM crm.deals WHERE tenant_id = NEW.tenant_id AND id = NEW.deal_id;
  IF d.status = 'open' THEN
    SELECT id INTO v_won FROM crm.pipeline_stages
     WHERE tenant_id = NEW.tenant_id AND pipeline_id = d.pipeline_id AND stage_kind = 'won' ORDER BY sort_order LIMIT 1;
    IF v_won IS NULL THEN RAISE EXCEPTION 'El flujo de venta no tiene etapa ganada' USING ERRCODE = 'CR004'; END IF;
    UPDATE crm.deals SET stage_id = v_won, customer_id = COALESCE(customer_id, NEW.customer_id),
                         estimated_value = round(NEW.total, 2)
     WHERE tenant_id = NEW.tenant_id AND id = d.id;
  ELSIF d.status <> 'won' THEN
    RAISE EXCEPTION 'El negocio está % : no genera contrato', d.status USING ERRCODE = 'CR006';
  END IF;
  SELECT count(*) INTO v_orders FROM crm.sales_orders
   WHERE tenant_id = NEW.tenant_id AND customer_id = NEW.customer_id AND status <> 'cancelled';
  UPDATE core.customers SET lifecycle_stage = CASE WHEN v_orders >= 2 THEN 'repeat' ELSE 'active' END
   WHERE tenant_id = NEW.tenant_id AND id = NEW.customer_id AND lifecycle_stage IN ('prospect','active','inactive');
  RETURN NULL;
END $$;
CREATE TRIGGER trg_sales_order_after_insert AFTER INSERT ON crm.sales_orders FOR EACH ROW EXECUTE FUNCTION crm.fn_sales_order_after_insert();

-- Crea el contrato desde la cotización aceptada
CREATE OR REPLACE FUNCTION crm.create_sales_order(p_quote_id uuid, p_order_kind text DEFAULT 'evento',
                                                  p_revenue_account_id uuid DEFAULT NULL, p_advance_account_id uuid DEFAULT NULL,
                                                  p_contract_attachment_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v_id uuid;
BEGIN
  INSERT INTO crm.sales_orders (tenant_id, quote_id, order_kind, title, revenue_account_id, advance_account_id, contract_attachment_id)
  VALUES (platform.current_tenant_id(), p_quote_id, p_order_kind, NULL, p_revenue_account_id, p_advance_account_id, p_contract_attachment_id)
  RETURNING id INTO v_id;
  RETURN v_id;
END $$;

-- ---- Plan de cobros --------------------------------------------------------
-- p_plan: [{"label":"Anticipo de reserva","kind":"anticipo","pct":50,"days_after_signature":0},
--          {"label":"Segundo pago","kind":"abono","pct":30,"days_before_service":15},
--          {"label":"Saldo","kind":"saldo","pct":20,"days_before_service":0}]  (o "amount" fijo y "due_date")
CREATE OR REPLACE FUNCTION crm.build_payment_schedule(p_order_id uuid, p_plan jsonb DEFAULT NULL, p_create_receivables boolean DEFAULT true)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
  o crm.sales_orders%ROWTYPE; c core.customers%ROWTYPE; v_plan jsonb; it jsonb; i integer := 0; n integer;
  v_total numeric; v_amt numeric; v_acc numeric := 0; v_pct numeric := 0; v_all_pct boolean := true; v_due date; v_rec uuid; v_sched uuid;
BEGIN
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = platform.current_tenant_id() AND id = p_order_id;
  IF NOT FOUND OR o.status IN ('cancelled','closed','draft') THEN
    RAISE EXCEPTION 'El contrato no existe o no está confirmado' USING ERRCODE = 'CR006';
  END IF;
  IF EXISTS (SELECT 1 FROM crm.payment_schedules WHERE tenant_id = o.tenant_id AND sales_order_id = o.id) THEN
    RAISE EXCEPTION 'El contrato ya tiene plan de cobros' USING ERRCODE = 'CR006';
  END IF;
  SELECT * INTO c FROM core.customers WHERE tenant_id = o.tenant_id AND id = o.customer_id;
  v_plan := COALESCE(p_plan, (SELECT t.default_payment_plan FROM crm.customer_types t WHERE t.tenant_id = o.tenant_id AND t.id = c.customer_type_id));
  n := COALESCE(jsonb_array_length(v_plan), 0);
  IF n = 0 THEN RAISE EXCEPTION 'No hay plan de cobros (ni en el tipo de cliente)' USING ERRCODE = 'CR006'; END IF;
  v_total := o.total;
  FOR it IN SELECT value FROM jsonb_array_elements(v_plan) LOOP
    IF it ? 'pct' THEN v_pct := v_pct + (it ->> 'pct')::numeric; v_acc := v_acc + round(v_total * (it ->> 'pct')::numeric / 100, 2);
    ELSIF it ? 'amount' THEN v_all_pct := false; v_acc := v_acc + (it ->> 'amount')::numeric;
    ELSE RAISE EXCEPTION 'Cada cuota necesita "pct" o "amount"' USING ERRCODE = 'CR006'; END IF;
  END LOOP;
  IF (v_all_pct AND v_pct <> 100) OR (NOT v_all_pct AND abs(v_acc - v_total) > 0.01 * n) THEN
    RAISE EXCEPTION 'El plan de cobros no suma el total del contrato (Q% contra Q%)', v_acc, v_total USING ERRCODE = 'CR006';
  END IF;
  v_acc := 0;
  FOR it IN SELECT value FROM jsonb_array_elements(v_plan) LOOP
    i := i + 1;
    v_amt := CASE WHEN i = n THEN v_total - v_acc
                  WHEN it ? 'pct' THEN round(v_total * (it ->> 'pct')::numeric / 100, 2)
                  ELSE (it ->> 'amount')::numeric END;
    v_acc := v_acc + v_amt;
    v_due := COALESCE((it ->> 'due_date')::date,
                      o.service_date - (it ->> 'days_before_service')::integer,
                      (COALESCE(o.signed_at, now()))::date + (it ->> 'days_after_signature')::integer,
                      CURRENT_DATE);
    IF it ? 'days_before_service' AND o.service_date IS NULL THEN
      RAISE EXCEPTION 'El plan usa días antes del servicio pero el contrato no tiene fecha de servicio' USING ERRCODE = 'CR006';
    END IF;
    v_rec := NULL;
    IF p_create_receivables THEN
      INSERT INTO fin.receivables (tenant_id, counterparty_type, customer_id, counterparty_name, category, receivable_type, description,
                                   start_date, due_date, original_amount, balance, event_id)
      VALUES (o.tenant_id, 'customer', o.customer_id, c.name, CASE WHEN o.order_kind = 'evento' THEN 'eventos' ELSE 'otros' END,
              CASE WHEN o.order_kind = 'evento' THEN 'evento' ELSE 'otro' END,
              format('Contrato %s – %s', o.order_number, COALESCE(it ->> 'label', 'Cuota ' || i)),
              (COALESCE(o.signed_at, now()))::date, v_due, round(v_amt * o.fx_rate, 2), round(v_amt * o.fx_rate, 2), o.event_id)
      RETURNING id INTO v_rec;
    END IF;
    INSERT INTO crm.payment_schedules (tenant_id, sales_order_id, installment_no, label, milestone_kind, pct_of_total, amount, due_date, receivable_id)
    VALUES (o.tenant_id, o.id, i, COALESCE(it ->> 'label', 'Cuota ' || i), COALESCE(it ->> 'kind', 'abono'),
            (it ->> 'pct')::numeric, v_amt, v_due, v_rec);
  END LOOP;
  RETURN n;
END $$;

-- Recalcula lo abonado por cuota, el saldo de la CxC y el evento del POS
CREATE OR REPLACE FUNCTION crm.recompute_order_collections(p_order_id uuid)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE s record; v_paid numeric; v_status text; v_t uuid := platform.current_tenant_id(); v_eng uuid;
BEGIN
  FOR s IN SELECT * FROM crm.payment_schedules WHERE tenant_id = v_t AND sales_order_id = p_order_id ORDER BY installment_no LOOP
    SELECT COALESCE(sum(CASE WHEN p.payment_kind = 'reembolso' THEN -p.amount ELSE p.amount END), 0) INTO v_paid
      FROM crm.customer_payments p
     WHERE p.tenant_id = v_t AND p.payment_schedule_id = s.id AND p.status = 'confirmed';
    v_paid := GREATEST(v_paid, 0);
    v_status := CASE WHEN s.status = 'cancelled' THEN 'cancelled'
                     WHEN v_paid >= s.amount THEN 'paid'
                     WHEN s.due_date < CURRENT_DATE THEN 'overdue'
                     WHEN v_paid > 0 THEN 'partial'
                     ELSE 'pending' END;
    IF (v_paid, v_status) IS DISTINCT FROM (s.amount_paid, s.status) THEN
      UPDATE crm.payment_schedules SET amount_paid = v_paid, status = v_status WHERE tenant_id = v_t AND id = s.id;
    END IF;
    IF s.receivable_id IS NOT NULL THEN
      UPDATE fin.receivables
         SET balance = GREATEST(original_amount - round(v_paid * (SELECT fx_rate FROM crm.sales_orders WHERE tenant_id = v_t AND id = p_order_id), 2), 0),
             status = CASE WHEN original_amount - round(v_paid * (SELECT fx_rate FROM crm.sales_orders WHERE tenant_id = v_t AND id = p_order_id), 2) <= 0
                           THEN 'paid' WHEN v_paid > 0 THEN 'updated' ELSE 'open' END
       WHERE tenant_id = v_t AND id = s.receivable_id;
    END IF;
  END LOOP;
  SELECT id INTO v_eng FROM crm.engagements WHERE tenant_id = v_t AND sales_order_id = p_order_id AND event_id IS NOT NULL;
  IF v_eng IS NOT NULL AND platform.has_module_access('pos') THEN PERFORM crm.sync_pos_event(v_eng); END IF;
END $$;

CREATE OR REPLACE FUNCTION crm.refresh_overdue(p_as_of date DEFAULT CURRENT_DATE)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  UPDATE crm.payment_schedules SET status = 'overdue'
   WHERE tenant_id = platform.current_tenant_id() AND status IN ('pending','partial') AND due_date < p_as_of;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- ---- Cobros ----------------------------------------------------------------
CREATE OR REPLACE FUNCTION crm.fn_customer_payment_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  o crm.sales_orders%ROWTYPE; f fel.documents%ROWTYPE; t fin.transactions%ROWTYPE; m bank.movements%ROWTYPE;
  v_sign integer; v_collected numeric; v_becomes_confirmed boolean;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'pending' THEN RAISE EXCEPTION 'Un cobro confirmado no se borra: se anula con motivo' USING ERRCODE = 'CR003'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'void' THEN RAISE EXCEPTION 'Un cobro anulado es historial' USING ERRCODE = 'CR003'; END IF;
    IF OLD.status = 'confirmed' THEN
      IF (to_jsonb(NEW) - ARRAY['updated_at','fel_document_id','vat_amount','net_amount','journal_entry_id','attachment_id','status','void_reason'])
         <> (to_jsonb(OLD) - ARRAY['updated_at','fel_document_id','vat_amount','net_amount','journal_entry_id','attachment_id','status','void_reason'])
         OR NEW.status NOT IN ('confirmed','void')
         OR (OLD.fel_document_id IS NOT NULL AND NEW.fel_document_id IS DISTINCT FROM OLD.fel_document_id)
         OR (OLD.journal_entry_id IS NOT NULL AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id)
         OR (OLD.journal_entry_id IS NOT NULL AND NEW.fel_document_id IS DISTINCT FROM OLD.fel_document_id) THEN
        RAISE EXCEPTION 'Un cobro confirmado solo admite su factura FEL, su póliza, el comprobante o la anulación' USING ERRCODE = 'CR003';
      END IF;
      IF NEW.status = 'void' AND EXISTS (SELECT 1 FROM acct.journal_entries j WHERE j.tenant_id = NEW.tenant_id AND j.id = NEW.journal_entry_id AND j.status = 'posted') THEN
        RAISE EXCEPTION 'El cobro ya está contabilizado: reverse la póliza antes de anularlo' USING ERRCODE = 'CR003';
      END IF;
    END IF;
  END IF;
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = NEW.tenant_id AND id = NEW.sales_order_id;
  NEW.customer_id := COALESCE(NEW.customer_id, o.customer_id);
  IF NEW.customer_id <> o.customer_id THEN
    RAISE EXCEPTION 'El cobro no es del cliente del contrato' USING ERRCODE = 'CR008';
  END IF;
  v_sign := CASE WHEN NEW.payment_kind = 'reembolso' THEN -1 ELSE 1 END;
  NEW.amount_gtq := round(NEW.amount * NEW.fx_rate, 2);
  NEW.revenue_treatment := COALESCE(NEW.revenue_treatment,
                             CASE WHEN o.revenue_recognized_at IS NULL THEN 'advance_liability' ELSE 'direct_revenue' END);
  IF NEW.fel_document_id IS NOT NULL THEN
    SELECT * INTO f FROM fel.documents WHERE tenant_id = NEW.tenant_id AND id = NEW.fel_document_id;
    IF f.direction <> 'issued' OR f.status <> 'vigente' THEN
      RAISE EXCEPTION 'El cobro solo se liga a una factura FEL emitida y vigente' USING ERRCODE = 'CR008';
    END IF;
    IF f.customer_id IS NOT NULL AND f.customer_id <> NEW.customer_id THEN
      RAISE EXCEPTION 'La factura FEL es de otro cliente' USING ERRCODE = 'CR008';
    END IF;
    IF f.total < NEW.amount_gtq THEN
      RAISE EXCEPTION 'La factura FEL (Q%) es menor que el cobro (Q%)', f.total, NEW.amount_gtq USING ERRCODE = 'CR008';
    END IF;
    NEW.vat_amount := CASE WHEN f.total > 0 THEN round(NEW.amount_gtq * f.vat_amount / f.total, 2) ELSE 0 END;
  ELSE
    NEW.vat_amount := 0;
  END IF;
  NEW.net_amount := NEW.amount_gtq - NEW.vat_amount;
  IF NEW.payment_schedule_id IS NULL AND NEW.payment_kind <> 'reembolso' AND (TG_OP = 'INSERT' OR OLD.status = 'pending') THEN
    SELECT id INTO NEW.payment_schedule_id FROM crm.payment_schedules
     WHERE tenant_id = NEW.tenant_id AND sales_order_id = NEW.sales_order_id AND status IN ('pending','partial','overdue')
     ORDER BY installment_no LIMIT 1;
  END IF;

  v_becomes_confirmed := NEW.status = 'confirmed' AND (TG_OP = 'INSERT' OR OLD.status <> 'confirmed');
  IF v_becomes_confirmed THEN
    IF o.status = 'cancelled' AND NEW.payment_kind <> 'reembolso' THEN
      RAISE EXCEPTION 'El contrato está cancelado: no recibe cobros' USING ERRCODE = 'CR007';
    END IF;
    IF NEW.payment_kind = 'reembolso' THEN
      PERFORM crm.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'Un reembolso al cliente');
    END IF;
    IF NEW.fin_transaction_id IS NOT NULL THEN
      SELECT * INTO t FROM fin.transactions WHERE tenant_id = NEW.tenant_id AND id = NEW.fin_transaction_id;
      IF t.amount_gtq <> v_sign * NEW.amount_gtq OR (t.customer_id IS NOT NULL AND t.customer_id <> NEW.customer_id) THEN
        RAISE EXCEPTION 'La transacción ligada (Q%) no corresponde al cobro (Q%)', t.amount_gtq, v_sign * NEW.amount_gtq USING ERRCODE = 'CR008';
      END IF;
    END IF;
    IF NEW.bank_movement_id IS NOT NULL THEN
      SELECT * INTO m FROM bank.movements WHERE tenant_id = NEW.tenant_id AND id = NEW.bank_movement_id;
      IF (v_sign = 1 AND m.credit <> NEW.amount_gtq) OR (v_sign = -1 AND m.debit <> NEW.amount_gtq) THEN
        RAISE EXCEPTION 'El movimiento bancario no corresponde al cobro' USING ERRCODE = 'CR008';
      END IF;
    END IF;
    SELECT COALESCE(sum(CASE WHEN payment_kind = 'reembolso' THEN -amount_gtq ELSE amount_gtq END), 0) INTO v_collected
      FROM crm.customer_payments
     WHERE tenant_id = NEW.tenant_id AND sales_order_id = NEW.sales_order_id AND status = 'confirmed' AND id <> NEW.id;
    IF v_sign = 1 AND v_collected + NEW.amount_gtq > round(o.total * o.fx_rate, 2) THEN
      RAISE EXCEPTION 'El cobro excede el saldo del contrato (cobrado Q%, contrato Q%)', v_collected, round(o.total * o.fx_rate, 2)
        USING ERRCODE = 'CR007';
    END IF;
    IF v_sign = -1 AND NEW.amount_gtq > v_collected THEN
      RAISE EXCEPTION 'El reembolso excede lo cobrado (Q%)', v_collected USING ERRCODE = 'CR007';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_customer_payment_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.customer_payments
  FOR EACH ROW EXECUTE FUNCTION crm.fn_customer_payment_guard();

CREATE OR REPLACE FUNCTION crm.fn_customer_payment_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM crm.recompute_order_collections(COALESCE(NEW.sales_order_id, OLD.sales_order_id));
  RETURN NULL;
END $$;
CREATE TRIGGER trg_customer_payment_after AFTER INSERT OR UPDATE OR DELETE ON crm.customer_payments
  FOR EACH ROW EXECUTE FUNCTION crm.fn_customer_payment_after();

-- Registra el cobro en el libro de caja/bancos (fin.transactions) y lo confirma
CREATE OR REPLACE FUNCTION crm.record_customer_payment(p_payment_id uuid, p_money_account_id uuid)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE p crm.customer_payments%ROWTYPE; o crm.sales_orders%ROWTYPE; v_txn uuid; v_sign integer;
BEGIN
  SELECT * INTO p FROM crm.customer_payments WHERE tenant_id = platform.current_tenant_id() AND id = p_payment_id;
  IF NOT FOUND OR p.status <> 'pending' THEN RAISE EXCEPTION 'Solo se registra un cobro pendiente' USING ERRCODE = 'CR003'; END IF;
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = p.tenant_id AND id = p.sales_order_id;
  v_sign := CASE WHEN p.payment_kind = 'reembolso' THEN -1 ELSE 1 END;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, business_date, amount, currency, fx_rate, amount_gtq, account_id,
                                business_unit_id, customer_id, description, reference, payment_method_id, fel_document_id, event_id,
                                approval_request_id)
  VALUES (p.tenant_id, p_money_account_id, p.payment_date, p.payment_date, v_sign * p.amount, p.currency,
          CASE WHEN p.currency <> 'GTQ' THEN p.fx_rate END, v_sign * p.amount_gtq,
          CASE WHEN p.revenue_treatment = 'advance_liability' THEN o.advance_account_id ELSE o.revenue_account_id END,
          o.business_unit_id, p.customer_id, format('CRM %s – contrato %s %s', p.payment_kind, o.order_number, o.title),
          p.reference, p.payment_method_id, p.fel_document_id, o.event_id, p.approval_request_id)
  RETURNING id INTO v_txn;
  UPDATE crm.customer_payments SET fin_transaction_id = v_txn, status = 'confirmed' WHERE tenant_id = p.tenant_id AND id = p.id;
  RETURN v_txn;
END $$;

-- Póliza del cobro: Debe caja/bancos; Haber anticipos de clientes (pasivo) o ingreso, e IVA débito de la factura FEL
CREATE OR REPLACE FUNCTION crm.post_customer_payment(p_payment_id uuid, p_cash_account_id uuid, p_vat_account_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE p crm.customer_payments%ROWTYPE; o crm.sales_orders%ROWTYPE; v_credit uuid; v_e uuid;
BEGIN
  SELECT * INTO p FROM crm.customer_payments WHERE tenant_id = platform.current_tenant_id() AND id = p_payment_id;
  IF NOT FOUND OR p.status <> 'confirmed' THEN RAISE EXCEPTION 'Solo se contabiliza un cobro confirmado' USING ERRCODE = 'CR003'; END IF;
  IF p.journal_entry_id IS NOT NULL THEN RETURN p.journal_entry_id; END IF;
  IF p.payment_kind = 'reembolso' THEN
    RAISE EXCEPTION 'Los reembolsos se contabilizan con póliza manual aprobada' USING ERRCODE = 'CR009';
  END IF;
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = p.tenant_id AND id = p.sales_order_id;
  v_credit := CASE WHEN p.revenue_treatment = 'advance_liability' THEN o.advance_account_id ELSE o.revenue_account_id END;
  IF v_credit IS NULL OR p_cash_account_id IS NULL OR (p.vat_amount > 0 AND p_vat_account_id IS NULL) THEN
    RAISE EXCEPTION 'Faltan cuentas para contabilizar el cobro (caja, % , IVA)',
      CASE WHEN p.revenue_treatment = 'advance_liability' THEN 'anticipos de clientes' ELSE 'ingreso' END USING ERRCODE = 'CR009';
  END IF;
  v_e := acct.apply_posting_rule('crm_customer_advance', 'crm.customer_payments', p.id, p.payment_date,
           jsonb_build_object('total', p.amount_gtq, 'net_amount', p.net_amount, 'vat_amount', p.vat_amount,
                              'business_unit_id', o.business_unit_id,
                              'accounts', jsonb_build_object('cash', p_cash_account_id, 'credit_account', v_credit, 'vat_payable', COALESCE(p_vat_account_id, p_cash_account_id))),
           format('Cobro %s – contrato %s %s', p.payment_kind, o.order_number, o.title));
  UPDATE acct.journal_entries SET fin_transaction_id = p.fin_transaction_id, fel_document_id = p.fel_document_id,
                                  bank_movement_id = p.bank_movement_id
   WHERE tenant_id = p.tenant_id AND id = v_e AND status = 'draft';
  UPDATE crm.customer_payments SET journal_entry_id = v_e WHERE tenant_id = p.tenant_id AND id = p.id;
  RETURN v_e;
END $$;

-- Reconocimiento del ingreso al prestar el servicio: Debe anticipos de clientes / Haber ingreso
CREATE OR REPLACE FUNCTION crm.recognize_revenue(p_order_id uuid, p_date date)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE o crm.sales_orders%ROWTYPE; v_amt numeric; v_e uuid;
BEGIN
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = platform.current_tenant_id() AND id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Contrato inexistente' USING ERRCODE = 'CR006'; END IF;
  IF o.revenue_entry_id IS NOT NULL THEN RETURN o.revenue_entry_id; END IF;
  IF o.status NOT IN ('delivered','closed') OR o.service_date IS NULL OR o.service_date > p_date THEN
    RAISE EXCEPTION 'El ingreso se reconoce cuando el servicio ya se prestó (contrato %, servicio %)', o.status, o.service_date
      USING ERRCODE = 'CR009';
  END IF;
  IF o.advance_account_id IS NULL OR o.revenue_account_id IS NULL THEN
    RAISE EXCEPTION 'El contrato no tiene cuentas de anticipo e ingreso' USING ERRCODE = 'CR009';
  END IF;
  IF EXISTS (SELECT 1 FROM crm.customer_payments p LEFT JOIN acct.journal_entries j ON j.tenant_id = p.tenant_id AND j.id = p.journal_entry_id
              WHERE p.tenant_id = o.tenant_id AND p.sales_order_id = o.id AND p.status = 'confirmed'
                AND p.revenue_treatment = 'advance_liability' AND p.payment_kind <> 'reembolso' AND COALESCE(j.status, '') <> 'posted') THEN
    RAISE EXCEPTION 'Hay anticipos sin póliza contabilizada: contabilícelos primero' USING ERRCODE = 'CR009';
  END IF;
  SELECT COALESCE(sum(CASE WHEN payment_kind = 'reembolso' THEN -net_amount ELSE net_amount END), 0) INTO v_amt
    FROM crm.customer_payments
   WHERE tenant_id = o.tenant_id AND sales_order_id = o.id AND status = 'confirmed' AND revenue_treatment = 'advance_liability';
  IF v_amt <= 0 THEN RAISE EXCEPTION 'No hay anticipos por reconocer' USING ERRCODE = 'CR009'; END IF;
  v_e := acct.apply_posting_rule('crm_revenue_recognition', 'crm.sales_orders', o.id, p_date,
           jsonb_build_object('amount', v_amt, 'business_unit_id', o.business_unit_id,
                              'accounts', jsonb_build_object('advance', o.advance_account_id, 'revenue', o.revenue_account_id)),
           format('Reconocimiento de ingreso – contrato %s %s', o.order_number, o.title));
  UPDATE crm.sales_orders SET revenue_recognized_at = p_date, revenue_entry_id = v_e WHERE tenant_id = o.tenant_id AND id = o.id;
  RETURN v_e;
END $$;

-- ---- Ejecución: eventos o proyectos ---------------------------------------
-- Crea o actualiza el evento del POS (pos.events) desde el CRM: precio, anticipo, cobrado, costo de personal y otros costos.
CREATE OR REPLACE FUNCTION crm.sync_pos_event(p_engagement_id uuid)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE
  e crm.engagements%ROWTYPE; o crm.sales_orders%ROWTYPE; v_event uuid; v_contact text;
  v_dep numeric; v_dep_on date; v_rest numeric; v_rest_on date; v_staff numeric; v_other numeric; v_collected numeric; v_status text;
  v_fin boolean := platform.has_module_access('fin');
BEGIN
  SELECT * INTO e FROM crm.engagements WHERE tenant_id = platform.current_tenant_id() AND id = p_engagement_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Evento o proyecto inexistente' USING ERRCODE = 'CR012'; END IF;
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = e.tenant_id AND id = e.sales_order_id;
  SELECT full_name INTO v_contact FROM crm.customer_contacts WHERE tenant_id = e.tenant_id AND id = e.coordinator_contact_id;
  IF v_fin THEN
    SELECT COALESCE(sum(amount_gtq) FILTER (WHERE payment_kind = 'anticipo'), 0), min(payment_date) FILTER (WHERE payment_kind = 'anticipo'),
           COALESCE(sum(CASE WHEN payment_kind = 'reembolso' THEN -amount_gtq ELSE amount_gtq END), 0),
           max(payment_date) FILTER (WHERE payment_kind IN ('abono','saldo'))
      INTO v_dep, v_dep_on, v_collected, v_rest_on
      FROM crm.customer_payments WHERE tenant_id = e.tenant_id AND sales_order_id = o.id AND status = 'confirmed';
    v_rest := GREATEST(v_collected - v_dep, 0);
    SELECT COALESCE(sum(total_amount), 0) INTO v_staff FROM crm.engagement_staff
     WHERE tenant_id = e.tenant_id AND engagement_id = e.id AND payment_status <> 'cancelled';
    SELECT COALESCE(sum(net_amount), 0) INTO v_other FROM crm.engagement_expenses
     WHERE tenant_id = e.tenant_id AND engagement_id = e.id AND status <> 'cancelled';
  END IF;
  v_status := CASE WHEN e.status = 'cancelled' OR o.status = 'cancelled' THEN 'cancelled'
                   WHEN NOT v_fin THEN NULL
                   WHEN v_collected >= round(o.total * o.fx_rate, 2) AND v_collected > 0 THEN 'paid'
                   WHEN v_collected > 0 THEN 'deposit_paid'
                   ELSE 'confirmed' END;
  IF e.event_id IS NULL THEN
    INSERT INTO pos.events (tenant_id, branch_id, business_unit_id, event_date, name, customer_id, contact, guests_count, final_price,
                            deposit_amount, deposit_paid_on, final_payment_amount, final_paid_on, staff_cost, other_costs, status, notes)
    VALUES (e.tenant_id, e.branch_id, e.business_unit_id, e.service_date, e.name, e.customer_id, v_contact, e.guests_count,
            round(o.total * o.fx_rate, 2), COALESCE(v_dep, 0), v_dep_on, COALESCE(v_rest, 0), CASE WHEN v_rest > 0 THEN v_rest_on END,
            COALESCE(v_staff, 0), COALESCE(v_other, 0), COALESCE(v_status, 'confirmed'),
            format('Sincronizado desde CRM: contrato %s', o.order_number))
    RETURNING id INTO v_event;
    UPDATE crm.engagements SET event_id = v_event WHERE tenant_id = e.tenant_id AND id = e.id;
    UPDATE crm.sales_orders SET event_id = v_event WHERE tenant_id = e.tenant_id AND id = o.id AND event_id IS NULL;
    UPDATE fin.receivables r SET event_id = v_event
      FROM crm.payment_schedules s
     WHERE v_fin AND s.tenant_id = e.tenant_id AND s.sales_order_id = o.id AND r.tenant_id = s.tenant_id AND r.id = s.receivable_id;
  ELSE
    v_event := e.event_id;
    UPDATE pos.events SET event_date = e.service_date, name = e.name, customer_id = e.customer_id,
                          contact = COALESCE(v_contact, contact), guests_count = COALESCE(e.guests_count, guests_count),
                          final_price = round(o.total * o.fx_rate, 2),
                          deposit_amount = COALESCE(v_dep, deposit_amount), deposit_paid_on = CASE WHEN v_fin THEN v_dep_on ELSE deposit_paid_on END,
                          final_payment_amount = COALESCE(v_rest, final_payment_amount),
                          final_paid_on = CASE WHEN v_fin THEN CASE WHEN v_rest > 0 THEN v_rest_on END ELSE final_paid_on END,
                          staff_cost = COALESCE(v_staff, staff_cost), other_costs = COALESCE(v_other, other_costs),
                          status = COALESCE(v_status, status)
     WHERE tenant_id = e.tenant_id AND id = v_event;
  END IF;
  RETURN v_event;
END $$;

CREATE OR REPLACE FUNCTION crm.fn_engagement_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE o crm.sales_orders%ROWTYPE;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status NOT IN ('planned','cancelled') THEN RAISE EXCEPTION 'Un evento o proyecto en marcha no se borra' USING ERRCODE = 'CR003'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'INSERT' THEN
    SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = NEW.tenant_id AND id = NEW.sales_order_id;
    IF o.id IS NULL OR o.status IN ('cancelled','draft') THEN
      RAISE EXCEPTION 'El evento o proyecto nace de un contrato confirmado' USING ERRCODE = 'CR006';
    END IF;
    NEW.customer_id := o.customer_id; NEW.deal_id := COALESCE(NEW.deal_id, o.deal_id);
    NEW.name := COALESCE(NEW.name, o.title);
    NEW.service_date := COALESCE(NEW.service_date, o.service_date);
    NEW.venue := COALESCE(NEW.venue, o.venue);
    NEW.guests_count := COALESCE(NEW.guests_count, o.guests_count);
    NEW.business_unit_id := COALESCE(NEW.business_unit_id, o.business_unit_id);
    NEW.branch_id := COALESCE(NEW.branch_id, o.branch_id);
    NEW.event_id := COALESCE(NEW.event_id, o.event_id);
    IF NEW.budget_revenue = 0 THEN NEW.budget_revenue := round(o.net_amount * o.fx_rate, 2); END IF;
    IF NEW.budget_cost = 0 THEN NEW.budget_cost := round(o.estimated_cost * o.fx_rate, 2); END IF;
    RETURN NEW;
  END IF;
  IF OLD.status IN ('closed','cancelled') AND (to_jsonb(NEW) - 'updated_at') <> (to_jsonb(OLD) - 'updated_at') THEN
    RAISE EXCEPTION 'Un evento o proyecto % es historial', OLD.status USING ERRCODE = 'CR003';
  END IF;
  IF NEW.sales_order_id <> OLD.sales_order_id OR NEW.customer_id <> OLD.customer_id THEN
    RAISE EXCEPTION 'El evento no cambia de contrato ni de cliente' USING ERRCODE = 'CR003';
  END IF;
  IF NEW.status = 'completed' AND OLD.status <> 'completed' THEN NEW.completed_at := COALESCE(NEW.completed_at, now()); END IF;
  IF NEW.status = 'closed' AND OLD.status <> 'closed' THEN
    IF OLD.status <> 'completed' THEN
      RAISE EXCEPTION 'Solo se cierra un evento o proyecto completado' USING ERRCODE = 'CR003';
    END IF;
    IF EXISTS (SELECT 1 FROM crm.engagement_staff WHERE tenant_id = NEW.tenant_id AND engagement_id = NEW.id AND payment_status IN ('pending','approved')) THEN
      RAISE EXCEPTION 'Hay pagos a personal pendientes: páguelos o cancélelos antes de cerrar' USING ERRCODE = 'CR012';
    END IF;
    IF EXISTS (SELECT 1 FROM crm.engagement_expenses WHERE tenant_id = NEW.tenant_id AND engagement_id = NEW.id AND status = 'draft') THEN
      RAISE EXCEPTION 'Hay costos en borrador: apruébelos o cancélelos antes de cerrar' USING ERRCODE = 'CR012';
    END IF;
    NEW.closed_at := COALESCE(NEW.closed_at, now());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_engagement_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.engagements FOR EACH ROW EXECUTE FUNCTION crm.fn_engagement_guard();

CREATE OR REPLACE FUNCTION crm.fn_engagement_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.event_id IS NULL AND NEW.engagement_kind = 'evento' AND platform.has_module_access('pos') THEN
      PERFORM crm.sync_pos_event(NEW.id);
    ELSIF NEW.event_id IS NOT NULL THEN
      UPDATE crm.sales_orders SET event_id = NEW.event_id WHERE tenant_id = NEW.tenant_id AND id = NEW.sales_order_id AND event_id IS NULL;
    END IF;
    UPDATE crm.sales_orders SET status = 'in_progress'
     WHERE tenant_id = NEW.tenant_id AND id = NEW.sales_order_id AND status = 'confirmed' AND NEW.status = 'in_progress';
    RETURN NULL;
  END IF;
  IF NEW.status <> OLD.status THEN
    UPDATE crm.sales_orders SET status = CASE NEW.status WHEN 'in_progress' THEN 'in_progress' WHEN 'completed' THEN 'delivered'
                                              WHEN 'closed' THEN 'closed' END
     WHERE tenant_id = NEW.tenant_id AND id = NEW.sales_order_id
       AND ((NEW.status = 'in_progress' AND status = 'confirmed')
         OR (NEW.status = 'completed' AND status IN ('confirmed','in_progress'))
         OR (NEW.status = 'closed' AND status IN ('confirmed','in_progress','delivered')));
    IF NEW.event_id IS NOT NULL AND platform.has_module_access('pos') THEN PERFORM crm.sync_pos_event(NEW.id); END IF;
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_engagement_after AFTER INSERT OR UPDATE ON crm.engagements FOR EACH ROW EXECUTE FUNCTION crm.fn_engagement_after();

CREATE OR REPLACE FUNCTION crm.create_engagement(p_order_id uuid, p_manager_employee_id uuid DEFAULT NULL,
                                                 p_coordinator_contact_id uuid DEFAULT NULL, p_kind text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE o crm.sales_orders%ROWTYPE; v_id uuid;
BEGIN
  SELECT * INTO o FROM crm.sales_orders WHERE tenant_id = platform.current_tenant_id() AND id = p_order_id;
  INSERT INTO crm.engagements (tenant_id, sales_order_id, customer_id, engagement_kind, name, service_date, manager_employee_id,
                               coordinator_contact_id, status)
  VALUES (o.tenant_id, o.id, o.customer_id,
          COALESCE(p_kind, CASE o.order_kind WHEN 'evento' THEN 'evento' WHEN 'proyecto' THEN 'proyecto' ELSE 'servicio' END),
          o.title, o.service_date, p_manager_employee_id, p_coordinator_contact_id, 'confirmed')
  RETURNING id INTO v_id;
  RETURN v_id;
END $$;

-- ---- Personal asignado: tarifa, bono, propina y viáticos con aprobación humana ----
CREATE OR REPLACE FUNCTION crm.fn_engagement_staff_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_eng_status text; v_total numeric; t fin.transactions%ROWTYPE;
  v_money text[] := ARRAY['employee_id','supplier_id','staff_role','rate_type','agreed_rate','units','bonus_amount','tip_amount',
                          'viaticos_transport','viaticos_food','viaticos_lodging','viaticos_other','payout_method','engagement_id'];
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.payment_status NOT IN ('pending','cancelled') THEN
      RAISE EXCEPTION 'Una asignación aprobada o pagada no se borra' USING ERRCODE = 'CR003';
    END IF;
    RETURN OLD;
  END IF;
  SELECT status INTO v_eng_status FROM crm.engagements WHERE tenant_id = NEW.tenant_id AND id = NEW.engagement_id;
  IF v_eng_status IN ('closed','cancelled') THEN
    RAISE EXCEPTION 'El evento o proyecto está %', v_eng_status USING ERRCODE = 'CR003';
  END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.payment_status <> 'pending' THEN RAISE EXCEPTION 'Una asignación nace pendiente de aprobación' USING ERRCODE = 'CR003'; END IF;
    RETURN NEW;
  END IF;
  IF OLD.payment_status IN ('paid','cancelled')
     AND ((to_jsonb(NEW) - ARRAY['updated_at','journal_entry_id','notes','base_amount','viaticos_total','labor_amount','total_amount'])
          <> (to_jsonb(OLD) - ARRAY['updated_at','journal_entry_id','notes','base_amount','viaticos_total','labor_amount','total_amount'])
          OR (OLD.journal_entry_id IS NOT NULL AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id)) THEN
    RAISE EXCEPTION 'Una asignación % es historial', OLD.payment_status USING ERRCODE = 'CR003';
  END IF;
  IF OLD.payment_status = 'approved' AND (SELECT bool_or((to_jsonb(NEW) -> k) IS DISTINCT FROM (to_jsonb(OLD) -> k)) FROM unnest(v_money) k) THEN
    RAISE EXCEPTION 'Los montos de una asignación aprobada no cambian (cancélela y cree otra)' USING ERRCODE = 'CR003';
  END IF;
  IF NEW.payment_status <> OLD.payment_status THEN
    IF NEW.payment_status = 'approved' AND OLD.payment_status = 'pending' THEN
      PERFORM crm.assert_human_approval(NEW.tenant_id, NEW.approval_request_id, 'El pago a personal del evento');
      NEW.approved_at := COALESCE(NEW.approved_at, now());
    ELSIF NEW.payment_status = 'paid' AND OLD.payment_status = 'approved' THEN
      NEW.paid_at := COALESCE(NEW.paid_at, now());
      IF (NEW.payout_method = 'planilla' AND NEW.payroll_run_id IS NULL)
         OR (NEW.payout_method = 'factura_proveedor' AND NEW.bill_id IS NULL)
         OR (NEW.payout_method IN ('efectivo','transferencia') AND NEW.fin_transaction_id IS NULL) THEN
        RAISE EXCEPTION 'Para marcar el pago (%) falta su vínculo: planilla, factura del proveedor o transacción', NEW.payout_method
          USING ERRCODE = 'CR010';
      END IF;
      IF NEW.fin_transaction_id IS NOT NULL THEN
        v_total := round(NEW.agreed_rate * NEW.units, 2) + NEW.bonus_amount + NEW.tip_amount
                 + NEW.viaticos_transport + NEW.viaticos_food + NEW.viaticos_lodging + NEW.viaticos_other;
        SELECT * INTO t FROM fin.transactions WHERE tenant_id = NEW.tenant_id AND id = NEW.fin_transaction_id;
        IF t.amount_gtq <> -v_total THEN
          RAISE EXCEPTION 'La transacción (Q%) no corresponde al pago (Q%)', t.amount_gtq, -v_total USING ERRCODE = 'CR010';
        END IF;
      END IF;
    ELSIF NEW.payment_status = 'cancelled' AND OLD.payment_status IN ('pending','approved') THEN
      NULL;
    ELSE
      RAISE EXCEPTION 'Cambio de estado de pago no permitido: % → %', OLD.payment_status, NEW.payment_status USING ERRCODE = 'CR003';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_engagement_staff_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.engagement_staff
  FOR EACH ROW EXECUTE FUNCTION crm.fn_engagement_staff_guard();

CREATE OR REPLACE FUNCTION crm.fn_engagement_cost_after()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_eng uuid := COALESCE(NEW.engagement_id, OLD.engagement_id); v_t uuid := COALESCE(NEW.tenant_id, OLD.tenant_id);
BEGIN
  IF platform.has_module_access('pos') AND EXISTS (SELECT 1 FROM crm.engagements WHERE tenant_id = v_t AND id = v_eng AND event_id IS NOT NULL) THEN
    PERFORM crm.sync_pos_event(v_eng);
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_engagement_staff_after AFTER INSERT OR UPDATE OR DELETE ON crm.engagement_staff
  FOR EACH ROW EXECUTE FUNCTION crm.fn_engagement_cost_after();

-- Paga en efectivo o transferencia una asignación aprobada (crea la salida en fin.transactions)
CREATE OR REPLACE FUNCTION crm.pay_staff_assignment(p_staff_id uuid, p_money_account_id uuid, p_expense_account_id uuid DEFAULT NULL,
                                                    p_date date DEFAULT CURRENT_DATE)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE s crm.engagement_staff%ROWTYPE; e crm.engagements%ROWTYPE; v_txn uuid; v_name text;
BEGIN
  SELECT * INTO s FROM crm.engagement_staff WHERE tenant_id = platform.current_tenant_id() AND id = p_staff_id;
  IF NOT FOUND OR s.payment_status <> 'approved' THEN RAISE EXCEPTION 'Solo se paga una asignación aprobada' USING ERRCODE = 'CR003'; END IF;
  IF s.payout_method NOT IN ('efectivo','transferencia') THEN
    RAISE EXCEPTION 'La asignación se paga por %', s.payout_method USING ERRCODE = 'CR010';
  END IF;
  SELECT * INTO e FROM crm.engagements WHERE tenant_id = s.tenant_id AND id = s.engagement_id;
  SELECT COALESCE((SELECT full_name FROM hr.employees WHERE tenant_id = s.tenant_id AND id = s.employee_id),
                  (SELECT name FROM core.suppliers WHERE tenant_id = s.tenant_id AND id = s.supplier_id)) INTO v_name;
  INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, business_date, amount, amount_gtq, account_id, business_unit_id,
                                employee_id, supplier_id, description, counterparty, event_id)
  VALUES (s.tenant_id, p_money_account_id, p_date, e.service_date, -s.total_amount, -s.total_amount, p_expense_account_id, e.business_unit_id,
          s.employee_id, s.supplier_id, format('Pago evento %s: %s (%s), viáticos Q%s', e.name, v_name, s.staff_role, s.viaticos_total),
          v_name, e.event_id)
  RETURNING id INTO v_txn;
  UPDATE crm.engagement_staff SET payment_status = 'paid', fin_transaction_id = v_txn, paid_at = p_date::timestamptz
   WHERE tenant_id = s.tenant_id AND id = s.id;
  RETURN v_txn;
END $$;

-- Póliza del pago a personal: Debe mano de obra de eventos y viáticos / Haber caja, bancos o CxP
CREATE OR REPLACE FUNCTION crm.post_staff_payout(p_staff_id uuid, p_labor_account_id uuid, p_viaticos_account_id uuid, p_payment_account_id uuid)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE s crm.engagement_staff%ROWTYPE; e crm.engagements%ROWTYPE; v_e uuid; v_date date;
BEGIN
  SELECT * INTO s FROM crm.engagement_staff WHERE tenant_id = platform.current_tenant_id() AND id = p_staff_id;
  IF NOT FOUND OR s.payment_status <> 'paid' THEN RAISE EXCEPTION 'Solo se contabiliza un pago realizado' USING ERRCODE = 'CR003'; END IF;
  IF s.journal_entry_id IS NOT NULL THEN RETURN s.journal_entry_id; END IF;
  IF s.payout_method = 'planilla' THEN
    RAISE EXCEPTION 'El pago por planilla se contabiliza en la póliza de planilla' USING ERRCODE = 'CR009';
  END IF;
  IF p_labor_account_id IS NULL OR p_payment_account_id IS NULL OR (s.viaticos_total > 0 AND p_viaticos_account_id IS NULL) THEN
    RAISE EXCEPTION 'Faltan cuentas para contabilizar el pago a personal' USING ERRCODE = 'CR009';
  END IF;
  SELECT * INTO e FROM crm.engagements WHERE tenant_id = s.tenant_id AND id = s.engagement_id;
  SELECT COALESCE((SELECT txn_date FROM fin.transactions WHERE tenant_id = s.tenant_id AND id = s.fin_transaction_id), s.paid_at::date) INTO v_date;
  v_e := acct.apply_posting_rule('crm_staff_payout', 'crm.engagement_staff', s.id, v_date,
           jsonb_build_object('total', s.total_amount, 'labor_amount', s.labor_amount, 'viaticos_amount', s.viaticos_total,
                              'business_unit_id', e.business_unit_id,
                              'accounts', jsonb_build_object('labor', p_labor_account_id, 'viaticos', COALESCE(p_viaticos_account_id, p_labor_account_id), 'payment', p_payment_account_id)),
           format('Pago a personal – %s (%s)', e.name, s.staff_role));
  UPDATE acct.journal_entries SET fin_transaction_id = s.fin_transaction_id WHERE tenant_id = s.tenant_id AND id = v_e AND status = 'draft';
  UPDATE crm.engagement_staff SET journal_entry_id = v_e WHERE tenant_id = s.tenant_id AND id = s.id;
  RETURN v_e;
END $$;

-- ---- Costos directos y viáticos -------------------------------------------
CREATE OR REPLACE FUNCTION crm.fn_engagement_expense_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_eng_status text; f fel.documents%ROWTYPE; m inv.movements%ROWTYPE; v fin.petty_cash_vouchers%ROWTYPE; b fin.bills%ROWTYPE;
        t fin.transactions%ROWTYPE;
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'Solo se borra un costo en borrador' USING ERRCODE = 'CR003'; END IF;
    RETURN OLD;
  END IF;
  SELECT status INTO v_eng_status FROM crm.engagements WHERE tenant_id = NEW.tenant_id AND id = NEW.engagement_id;
  IF v_eng_status IN ('closed','cancelled') THEN
    RAISE EXCEPTION 'El evento o proyecto está %', v_eng_status USING ERRCODE = 'CR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IN ('paid','cancelled')
     AND ((to_jsonb(NEW) - ARRAY['updated_at','journal_entry_id','attachment_id','notes','net_amount'])
          <> (to_jsonb(OLD) - ARRAY['updated_at','journal_entry_id','attachment_id','notes','net_amount'])
          OR (OLD.journal_entry_id IS NOT NULL AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id)) THEN
    RAISE EXCEPTION 'Un costo % es historial', OLD.status USING ERRCODE = 'CR003';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.journal_entry_id IS NOT NULL
     AND (NEW.amount, NEW.vat_amount, NEW.account_id, NEW.status) IS DISTINCT FROM (OLD.amount, OLD.vat_amount, OLD.account_id, OLD.status)
     AND NOT (OLD.status = 'approved' AND NEW.status = 'paid') THEN
    RAISE EXCEPTION 'El costo ya tiene póliza: no cambia de monto ni de cuenta' USING ERRCODE = 'CR003';
  END IF;
  IF NEW.source_kind = 'caja_chica' AND NEW.petty_cash_voucher_id IS NOT NULL THEN
    SELECT * INTO v FROM fin.petty_cash_vouchers WHERE tenant_id = NEW.tenant_id AND id = NEW.petty_cash_voucher_id;
    NEW.amount := COALESCE(NEW.amount, v.amount); NEW.account_id := COALESCE(NEW.account_id, v.account_id);
    IF NEW.amount <> v.amount THEN RAISE EXCEPTION 'El costo no coincide con el vale de caja chica (Q%)', v.amount USING ERRCODE = 'CR011'; END IF;
  ELSIF NEW.source_kind = 'factura_proveedor' AND NEW.bill_id IS NOT NULL THEN
    SELECT * INTO b FROM fin.bills WHERE tenant_id = NEW.tenant_id AND id = NEW.bill_id;
    NEW.amount := COALESCE(NEW.amount, b.total); NEW.account_id := COALESCE(NEW.account_id, b.account_id);
    NEW.supplier_id := COALESCE(NEW.supplier_id, b.supplier_id); NEW.fel_document_id := COALESCE(NEW.fel_document_id, b.fel_document_id);
  ELSIF NEW.source_kind = 'inventario' AND NEW.inv_movement_id IS NOT NULL THEN
    SELECT * INTO m FROM inv.movements WHERE tenant_id = NEW.tenant_id AND id = NEW.inv_movement_id;
    IF m.quantity >= 0 THEN
      RAISE EXCEPTION 'El costo de inventario debe ligarse a una salida (cantidad negativa)' USING ERRCODE = 'CR011';
    END IF;
    NEW.amount := COALESCE(NEW.amount, round(abs(COALESCE(m.subtotal, m.quantity * m.unit_cost)), 2));
    IF NEW.amount IS NULL THEN RAISE EXCEPTION 'La salida de inventario no tiene costo' USING ERRCODE = 'CR011'; END IF;
    IF NEW.vat_amount <> 0 THEN RAISE EXCEPTION 'Una salida de inventario no lleva IVA' USING ERRCODE = 'CR011'; END IF;
  END IF;
  IF NEW.fel_document_id IS NOT NULL THEN
    SELECT * INTO f FROM fel.documents WHERE tenant_id = NEW.tenant_id AND id = NEW.fel_document_id;
    IF f.direction <> 'received' OR f.status <> 'vigente' THEN
      RAISE EXCEPTION 'Un costo solo se liga a una factura FEL recibida y vigente' USING ERRCODE = 'CR011';
    END IF;
    NEW.supplier_id := COALESCE(NEW.supplier_id, f.supplier_id);
  END IF;
  IF NEW.status = 'paid' AND NEW.fin_transaction_id IS NOT NULL THEN
    SELECT * INTO t FROM fin.transactions WHERE tenant_id = NEW.tenant_id AND id = NEW.fin_transaction_id;
    IF t.amount_gtq <> -NEW.amount THEN
      RAISE EXCEPTION 'La transacción (Q%) no corresponde al costo (Q%)', t.amount_gtq, -NEW.amount USING ERRCODE = 'CR011';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_engagement_expense_guard BEFORE INSERT OR UPDATE OR DELETE ON crm.engagement_expenses
  FOR EACH ROW EXECUTE FUNCTION crm.fn_engagement_expense_guard();
CREATE TRIGGER trg_engagement_expense_after AFTER INSERT OR UPDATE OR DELETE ON crm.engagement_expenses
  FOR EACH ROW EXECUTE FUNCTION crm.fn_engagement_cost_after();

-- Póliza del costo: Debe costo/gasto (neto) e IVA crédito / Haber caja, CxP, caja chica o inventario
CREATE OR REPLACE FUNCTION crm.post_engagement_expense(p_expense_id uuid, p_credit_account_id uuid, p_vat_account_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE x crm.engagement_expenses%ROWTYPE; e crm.engagements%ROWTYPE; v_e uuid;
BEGIN
  SELECT * INTO x FROM crm.engagement_expenses WHERE tenant_id = platform.current_tenant_id() AND id = p_expense_id;
  IF NOT FOUND OR x.status NOT IN ('approved','paid') THEN RAISE EXCEPTION 'Solo se contabiliza un costo aprobado o pagado' USING ERRCODE = 'CR003'; END IF;
  IF x.journal_entry_id IS NOT NULL THEN RETURN x.journal_entry_id; END IF;
  IF x.account_id IS NULL OR p_credit_account_id IS NULL OR (x.vat_amount > 0 AND p_vat_account_id IS NULL) THEN
    RAISE EXCEPTION 'Faltan cuentas para contabilizar el costo (gasto, contrapartida, IVA)' USING ERRCODE = 'CR009';
  END IF;
  SELECT * INTO e FROM crm.engagements WHERE tenant_id = x.tenant_id AND id = x.engagement_id;
  v_e := acct.apply_posting_rule('crm_engagement_expense', 'crm.engagement_expenses', x.id, x.expense_date,
           jsonb_build_object('total', x.amount, 'net_amount', x.net_amount, 'vat_amount', x.vat_amount, 'business_unit_id', e.business_unit_id,
                              'accounts', jsonb_build_object('expense', x.account_id, 'vat_credit', COALESCE(p_vat_account_id, x.account_id), 'payment', p_credit_account_id)),
           format('Costo %s – %s: %s', x.expense_kind, e.name, x.description));
  UPDATE acct.journal_entries SET fin_transaction_id = x.fin_transaction_id, fel_document_id = x.fel_document_id
   WHERE tenant_id = x.tenant_id AND id = v_e AND status = 'draft';
  UPDATE crm.engagement_expenses SET journal_entry_id = v_e WHERE tenant_id = x.tenant_id AND id = x.id;
  RETURN v_e;
END $$;

-- ---- Reglas de contabilización del CRM (cuentas resueltas por cada función) ----
CREATE OR REPLACE FUNCTION crm.seed_posting_rules(p_valid_from date DEFAULT DATE '2000-01-01')
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v_t uuid := platform.current_tenant_id(); r record; v_rule uuid; n integer := 0;
BEGIN
  FOR r IN SELECT * FROM (VALUES
      ('crm_anticipo_cliente',  'crm_customer_advance',    'ingreso', 'Cobro a cliente: anticipo (pasivo) o ingreso directo',
       '[["debit","cash","total"],["credit","credit_account","net_amount"],["credit","vat_payable","vat_amount"]]'::jsonb),
      ('crm_reconocer_ingreso', 'crm_revenue_recognition', 'diario',  'Reconocimiento del ingreso al prestar el servicio',
       '[["debit","advance","amount"],["credit","revenue","amount"]]'::jsonb),
      ('crm_costo_evento',      'crm_engagement_expense',  'egreso',  'Costo directo o viático de evento/proyecto',
       '[["debit","expense","net_amount"],["debit","vat_credit","vat_amount"],["credit","payment","total"]]'::jsonb),
      ('crm_pago_personal',     'crm_staff_payout',        'egreso',  'Pago a personal de evento/proyecto',
       '[["debit","labor","labor_amount"],["debit","viaticos","viaticos_amount"],["credit","payment","total"]]'::jsonb)
    ) AS x(code, ev, et, descr, lines)
  LOOP
    IF EXISTS (SELECT 1 FROM acct.posting_rules WHERE tenant_id = v_t AND rule_code = r.code) THEN CONTINUE; END IF;
    INSERT INTO acct.posting_rules (tenant_id, rule_code, event_type, entry_type, description, status, valid_from, process_key, approved_by)
    VALUES (v_t, r.code, r.ev, r.et, r.descr, 'active', p_valid_from, 'crm.' || r.code, 'seed')
    RETURNING id INTO v_rule;
    INSERT INTO acct.posting_rule_lines (tenant_id, posting_rule_id, line_no, side, account_resolver, amount_source, use_source_business_unit)
    SELECT v_t, v_rule, ord::smallint, l ->> 0, l ->> 1, l ->> 2, true
      FROM jsonb_array_elements(r.lines) WITH ORDINALITY AS a(l, ord);
    n := n + 1;
  END LOOP;
  RETURN n;
END $$;
