-- =============================================================================
-- POS (v2.1) – SOPORTE DE ÓRDENES EN VIVO: salones y mesas, modificadores,
-- combos y comandas de cocina/barra. Sigue siendo compatible con POS: las
-- columnas nuevas son opcionales y pos.sales.table_label se conserva.
-- Códigos de error propios:
--   PO001 faltan modificadores obligatorios o se excede el máximo del grupo
--   PO002 la mesa no está disponible          PO003 comanda excede lo vendido / orden cerrada
--   PO004 modificador no permitido para el ítem o combo mal formado
-- =============================================================================

-- Áreas / salones (Barra, Terraza, Salón, VIP)
CREATE TABLE pos.dining_areas (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    branch_id     uuid NOT NULL,
    code          text NOT NULL,
    name          text NOT NULL,
    area_type     text NOT NULL DEFAULT 'salon' CHECK (area_type IN ('bar','salon','terrace','vip','outdoor','events','other')),
    sort_order    integer NOT NULL DEFAULT 0,
    is_active     boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, branch_id) REFERENCES platform.branches (tenant_id, id),
    UNIQUE (tenant_id, branch_id, code)
);

-- Mesas (o posiciones de barra)
CREATE TABLE pos.tables (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    dining_area_id uuid NOT NULL,
    code           text NOT NULL,
    capacity       integer NOT NULL DEFAULT 2 CHECK (capacity > 0),
    status         text NOT NULL DEFAULT 'available' CHECK (status IN ('available','occupied','reserved','disabled')),
    layout         jsonb,                        -- posición en el plano {"x":10,"y":20,"shape":"round"}
    is_active      boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, dining_area_id) REFERENCES pos.dining_areas (tenant_id, id),
    UNIQUE (tenant_id, dining_area_id, code)
);

-- Integración con las tablas existentes ------------------------------------
ALTER TABLE pos.sales ADD COLUMN table_id uuid;
ALTER TABLE pos.sales ADD FOREIGN KEY (tenant_id, table_id) REFERENCES pos.tables (tenant_id, id);
CREATE UNIQUE INDEX sales_one_open_per_table_uq ON pos.sales (tenant_id, table_id) WHERE status = 'open' AND table_id IS NOT NULL;

ALTER TABLE pos.menu_items ADD COLUMN item_kind text NOT NULL DEFAULT 'single' CHECK (item_kind IN ('single','combo'));
ALTER TABLE pos.menu_items ADD COLUMN station text CHECK (station IN ('bar','cocina','cafeteria','otro'));   -- estación que lo prepara por defecto
ALTER TABLE pos.menu_items ADD COLUMN is_available boolean NOT NULL DEFAULT true;                          -- 86 / agotado
CREATE UNIQUE INDEX menu_items_id_kind_uq ON pos.menu_items (tenant_id, id, item_kind);

ALTER TABLE pos.sale_lines ADD COLUMN combo_parent_line_id uuid;     -- línea del combo al que pertenece este componente
ALTER TABLE pos.sale_lines ADD COLUMN notes text;
ALTER TABLE pos.sale_lines ADD FOREIGN KEY (tenant_id, combo_parent_line_id) REFERENCES pos.sale_lines (tenant_id, id) ON DELETE CASCADE;
ALTER TABLE pos.sale_lines ADD CHECK (combo_parent_line_id IS NULL OR combo_parent_line_id <> id);
CREATE UNIQUE INDEX sale_lines_id_sale_uq ON pos.sale_lines (tenant_id, id, sale_id);
CREATE INDEX sale_lines_item_idx ON pos.sale_lines (tenant_id, menu_item_id);

-- Mesa: llena table_label si falta, bloquea mesas deshabilitadas y mantiene el estado
CREATE OR REPLACE FUNCTION pos.fn_sale_table_before()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE t pos.tables%ROWTYPE;
BEGIN
  IF NEW.table_id IS NOT NULL THEN
    SELECT * INTO t FROM pos.tables WHERE tenant_id = NEW.tenant_id AND id = NEW.table_id;
    IF NEW.table_label IS NULL THEN NEW.table_label := t.code; END IF;
    IF NEW.status = 'open' AND (TG_OP = 'INSERT' OR OLD.table_id IS DISTINCT FROM NEW.table_id OR OLD.status <> 'open')
       AND (t.status = 'disabled' OR NOT t.is_active) THEN
      RAISE EXCEPTION 'La mesa % está deshabilitada', t.code USING ERRCODE = 'PO002';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_sale_table_before BEFORE INSERT OR UPDATE OF table_id, status ON pos.sales
  FOR EACH ROW EXECUTE FUNCTION pos.fn_sale_table_before();

CREATE OR REPLACE FUNCTION pos.fn_sale_table_after()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.table_id IS NOT NULL AND (OLD.table_id IS DISTINCT FROM NEW.table_id OR NEW.status <> 'open') THEN
    UPDATE pos.tables SET status = 'available'
     WHERE tenant_id = OLD.tenant_id AND id = OLD.table_id AND status = 'occupied'
       AND NOT EXISTS (SELECT 1 FROM pos.sales s WHERE s.tenant_id = OLD.tenant_id AND s.table_id = OLD.table_id
                          AND s.status = 'open' AND s.id <> NEW.id);
  END IF;
  IF NEW.table_id IS NOT NULL AND NEW.status = 'open' THEN
    UPDATE pos.tables SET status = 'occupied'
     WHERE tenant_id = NEW.tenant_id AND id = NEW.table_id AND status IN ('available','reserved');
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_sale_table_after AFTER INSERT OR UPDATE OF table_id, status ON pos.sales
  FOR EACH ROW EXECUTE FUNCTION pos.fn_sale_table_after();

-- Grupos de modificadores (Término, Mixer, Extras)
CREATE TABLE pos.modifier_groups (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    code          text NOT NULL,
    name          text NOT NULL,
    min_select    smallint NOT NULL DEFAULT 0 CHECK (min_select >= 0),
    max_select    smallint CHECK (max_select IS NULL OR max_select >= 1),     -- NULL = sin límite
    is_required   boolean NOT NULL DEFAULT false,
    is_active     boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, code),
    CHECK (max_select IS NULL OR min_select <= max_select),
    CHECK (is_required = (min_select >= 1))
);

-- Opciones: precio extra y, opcionalmente, producto de inventario a descontar
CREATE TABLE pos.modifiers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    modifier_group_id uuid NOT NULL,
    code              text NOT NULL,
    name              text NOT NULL,
    price_delta       core.money NOT NULL DEFAULT 0,       -- puede ser negativo (descuento por opción)
    product_id        uuid,                                 -- inv.products del mixer o extra
    inventory_qty     core.qty,                             -- cantidad a descontar por unidad de modificador
    is_default        boolean NOT NULL DEFAULT false,
    sort_order        integer NOT NULL DEFAULT 0,
    is_active         boolean NOT NULL DEFAULT true,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, modifier_group_id) REFERENCES pos.modifier_groups (tenant_id, id),
    FOREIGN KEY (tenant_id, product_id) REFERENCES inv.products (tenant_id, id),
    UNIQUE (tenant_id, modifier_group_id, code),
    CHECK ((product_id IS NULL) = (inventory_qty IS NULL)),
    CHECK (inventory_qty IS NULL OR inventory_qty > 0)
);
CREATE INDEX modifiers_product_idx ON pos.modifiers (tenant_id, product_id) WHERE product_id IS NOT NULL;

-- Qué grupos de modificadores aplican a cada ítem del menú
CREATE TABLE pos.menu_item_modifier_groups (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    menu_item_id      uuid NOT NULL,
    modifier_group_id uuid NOT NULL,
    sort_order        integer NOT NULL DEFAULT 0,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, menu_item_id) REFERENCES pos.menu_items (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, modifier_group_id) REFERENCES pos.modifier_groups (tenant_id, id),
    UNIQUE (tenant_id, menu_item_id, modifier_group_id)
);

-- Combos / paquetes: un ítem 'combo' agrupa ítems 'single' con cantidades
CREATE TABLE pos.menu_combo_items (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    combo_item_id     uuid NOT NULL,
    combo_item_kind   text NOT NULL DEFAULT 'combo' CHECK (combo_item_kind = 'combo'),
    component_item_id uuid NOT NULL,
    component_item_kind text NOT NULL DEFAULT 'single' CHECK (component_item_kind = 'single'),
    quantity          core.qty NOT NULL DEFAULT 1 CHECK (quantity > 0),
    price_share       core.money CHECK (price_share IS NULL OR price_share >= 0),   -- parte del precio del combo para costeo
    sort_order        integer NOT NULL DEFAULT 0,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, combo_item_id, combo_item_kind) REFERENCES pos.menu_items (tenant_id, id, item_kind) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, component_item_id, component_item_kind) REFERENCES pos.menu_items (tenant_id, id, item_kind),
    UNIQUE (tenant_id, combo_item_id, component_item_id)
);

-- Modificadores elegidos en una línea de la orden
CREATE TABLE pos.sale_line_modifiers (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sale_line_id      uuid NOT NULL,
    modifier_id       uuid NOT NULL,
    modifier_name     text,                                  -- copia del nombre al momento de la venta
    quantity          core.qty NOT NULL DEFAULT 1 CHECK (quantity > 0),
    unit_price_delta  core.money,                            -- si se omite, toma pos.modifiers.price_delta
    line_delta_total  core.money GENERATED ALWAYS AS (round(quantity * unit_price_delta, 2)) STORED,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sale_line_id) REFERENCES pos.sale_lines (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, modifier_id) REFERENCES pos.modifiers (tenant_id, id),
    UNIQUE (tenant_id, sale_line_id, modifier_id)
);
CREATE INDEX slm_modifier_idx ON pos.sale_line_modifiers (tenant_id, modifier_id);

-- Valida que el modificador aplique al ítem y no se pase del máximo del grupo; copia precio y nombre
CREATE OR REPLACE FUNCTION pos.fn_sale_line_modifier_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE m pos.modifiers%ROWTYPE; g pos.modifier_groups%ROWTYPE; l pos.sale_lines%ROWTYPE; v_n numeric;
BEGIN
  SELECT * INTO m FROM pos.modifiers WHERE tenant_id = NEW.tenant_id AND id = NEW.modifier_id;
  SELECT * INTO g FROM pos.modifier_groups WHERE tenant_id = NEW.tenant_id AND id = m.modifier_group_id;
  SELECT * INTO l FROM pos.sale_lines WHERE tenant_id = NEW.tenant_id AND id = NEW.sale_line_id;
  IF m.id IS NULL OR l.id IS NULL THEN
    RAISE EXCEPTION 'Modificador o línea de venta inexistente o sin acceso' USING ERRCODE = 'foreign_key_violation';
  END IF;
  IF NOT m.is_active OR NOT g.is_active THEN
    RAISE EXCEPTION 'El modificador "%" está inactivo', m.name USING ERRCODE = 'PO004';
  END IF;
  IF l.menu_item_id IS NULL OR NOT EXISTS (
       SELECT 1 FROM pos.menu_item_modifier_groups x WHERE x.tenant_id = NEW.tenant_id
          AND x.menu_item_id = l.menu_item_id AND x.modifier_group_id = g.id) THEN
    RAISE EXCEPTION 'El grupo "%" no aplica al ítem de la línea %', g.name, l.line_no USING ERRCODE = 'PO004';
  END IF;
  IF g.max_select IS NOT NULL THEN
    SELECT COALESCE(sum(s.quantity), 0) INTO v_n FROM pos.sale_line_modifiers s
      JOIN pos.modifiers mm ON mm.tenant_id = s.tenant_id AND mm.id = s.modifier_id
     WHERE s.tenant_id = NEW.tenant_id AND s.sale_line_id = NEW.sale_line_id AND mm.modifier_group_id = g.id
       AND (TG_OP = 'INSERT' OR s.id <> NEW.id);
    IF v_n + NEW.quantity > g.max_select THEN
      RAISE EXCEPTION 'El grupo "%" admite máximo % opción(es)', g.name, g.max_select USING ERRCODE = 'PO001';
    END IF;
  END IF;
  NEW.unit_price_delta := COALESCE(NEW.unit_price_delta, m.price_delta);
  NEW.modifier_name := COALESCE(NEW.modifier_name, m.name);
  RETURN NEW;
END $$;
CREATE TRIGGER trg_sale_line_modifier_guard BEFORE INSERT OR UPDATE ON pos.sale_line_modifiers
  FOR EACH ROW EXECUTE FUNCTION pos.fn_sale_line_modifier_guard();

-- Devuelve los grupos obligatorios que le faltan a una línea (vacío = completa)
CREATE OR REPLACE FUNCTION pos.missing_modifiers(p_sale_line_id uuid)
RETURNS TABLE (modifier_group_id uuid, group_name text, min_select smallint, selected numeric)
LANGUAGE sql STABLE AS $$
  SELECT g.id, g.name, g.min_select, COALESCE(sum(s.quantity), 0)
    FROM pos.sale_lines l
    JOIN pos.menu_item_modifier_groups x ON x.tenant_id = l.tenant_id AND x.menu_item_id = l.menu_item_id
    JOIN pos.modifier_groups g ON g.tenant_id = x.tenant_id AND g.id = x.modifier_group_id AND g.is_active AND g.min_select >= 1
    LEFT JOIN pos.modifiers m ON m.tenant_id = g.tenant_id AND m.modifier_group_id = g.id
    LEFT JOIN pos.sale_line_modifiers s ON s.tenant_id = l.tenant_id AND s.sale_line_id = l.id AND s.modifier_id = m.id
   WHERE l.tenant_id = platform.current_tenant_id() AND l.id = p_sale_line_id
   GROUP BY g.id, g.name, g.min_select
  HAVING COALESCE(sum(s.quantity), 0) < g.min_select
$$;

-- Comandas por estación
CREATE TABLE pos.kitchen_tickets (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    sale_id           uuid NOT NULL,
    ticket_no         integer,                                -- correlativo por orden (lo asigna el trigger)
    station           text NOT NULL CHECK (station IN ('bar','cocina','cafeteria','otro')),
    status            text NOT NULL DEFAULT 'queued' CHECK (status IN ('queued','preparing','ready','served','void')),
    priority          smallint NOT NULL DEFAULT 0,
    sent_at           timestamptz NOT NULL DEFAULT now(),
    started_at        timestamptz,
    ready_at          timestamptz,
    served_at         timestamptz,
    void_at           timestamptz,
    void_reason       text,
    prepared_by_employee_id uuid,
    notes             text,
    source_system     text,                    -- conector de origen ('pos','inventario','banco','fel','app_finanzas','hoja_calculo','manual')
    external_id       text,                    -- id en el sistema origen
    raw_ingestion_id  uuid,                    -- vínculo al registro crudo
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, sale_id) REFERENCES pos.sales (tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, prepared_by_employee_id) REFERENCES hr.employees (tenant_id, id),
    UNIQUE (tenant_id, sale_id, ticket_no),
    UNIQUE (tenant_id, id, sale_id),
    CHECK (started_at IS NULL OR started_at >= sent_at),
    CHECK (ready_at IS NULL OR ready_at >= sent_at),
    CHECK (served_at IS NULL OR (ready_at IS NOT NULL AND served_at >= ready_at)),
    CHECK (status NOT IN ('ready','served') OR ready_at IS NOT NULL),
    CHECK (status <> 'served' OR served_at IS NOT NULL),
    CHECK (status <> 'void' OR (void_at IS NOT NULL AND void_reason IS NOT NULL))
);
CREATE INDEX kt_queue_idx ON pos.kitchen_tickets (tenant_id, station, status, sent_at) WHERE status IN ('queued','preparing','ready');
CREATE INDEX kt_sale_idx ON pos.kitchen_tickets (tenant_id, sale_id);

CREATE TABLE pos.kitchen_ticket_lines (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         uuid NOT NULL REFERENCES platform.tenants (id) ON DELETE RESTRICT,
    ticket_id      uuid NOT NULL,
    sale_id        uuid NOT NULL,
    sale_line_id   uuid NOT NULL,
    quantity       core.qty NOT NULL CHECK (quantity > 0),
    prep_notes     text,
    status         text NOT NULL DEFAULT 'queued' CHECK (status IN ('queued','preparing','ready','served','void')),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, ticket_id, sale_id) REFERENCES pos.kitchen_tickets (tenant_id, id, sale_id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, sale_line_id, sale_id) REFERENCES pos.sale_lines (tenant_id, id, sale_id) ON DELETE CASCADE,
    UNIQUE (tenant_id, ticket_id, sale_line_id)
);
CREATE INDEX ktl_line_idx ON pos.kitchen_ticket_lines (tenant_id, sale_line_id);

CREATE OR REPLACE FUNCTION pos.fn_kitchen_ticket_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_sale text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT status INTO v_sale FROM pos.sales WHERE tenant_id = NEW.tenant_id AND id = NEW.sale_id;
    IF v_sale <> 'open' THEN
      RAISE EXCEPTION 'La orden está % : no admite comandas nuevas', v_sale USING ERRCODE = 'PO003';
    END IF;
    IF NEW.ticket_no IS NULL THEN
      SELECT COALESCE(max(ticket_no), 0) + 1 INTO NEW.ticket_no FROM pos.kitchen_tickets
       WHERE tenant_id = NEW.tenant_id AND sale_id = NEW.sale_id;
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.status IN ('served','void') AND NEW.status <> OLD.status THEN
    RAISE EXCEPTION 'La comanda % ya está %', OLD.ticket_no, OLD.status USING ERRCODE = 'PO003';
  END IF;
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NEW.status = 'preparing' THEN NEW.started_at := COALESCE(NEW.started_at, now());
    ELSIF NEW.status = 'ready' THEN NEW.started_at := COALESCE(NEW.started_at, now()); NEW.ready_at := COALESCE(NEW.ready_at, now());
    ELSIF NEW.status = 'served' THEN
      NEW.started_at := COALESCE(NEW.started_at, now()); NEW.ready_at := COALESCE(NEW.ready_at, now()); NEW.served_at := COALESCE(NEW.served_at, now());
    ELSIF NEW.status = 'void' THEN NEW.void_at := COALESCE(NEW.void_at, now());
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_kitchen_ticket_guard BEFORE INSERT OR UPDATE ON pos.kitchen_tickets
  FOR EACH ROW EXECUTE FUNCTION pos.fn_kitchen_ticket_guard();

-- Una línea no se envía a cocina más veces de lo vendido y debe tener sus modificadores obligatorios
CREATE OR REPLACE FUNCTION pos.fn_kitchen_ticket_line_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_sold numeric; v_sent numeric; v_miss text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT quantity INTO v_sold FROM pos.sale_lines WHERE tenant_id = NEW.tenant_id AND id = NEW.sale_line_id;
    SELECT COALESCE(sum(quantity), 0) INTO v_sent FROM pos.kitchen_ticket_lines
     WHERE tenant_id = NEW.tenant_id AND sale_line_id = NEW.sale_line_id AND status <> 'void';
    IF v_sent + NEW.quantity > v_sold THEN
      RAISE EXCEPTION 'Se enviarían % unidad(es) a cocina y la línea vendió %', v_sent + NEW.quantity, v_sold USING ERRCODE = 'PO003';
    END IF;
    SELECT string_agg(group_name, ', ') INTO v_miss FROM pos.missing_modifiers(NEW.sale_line_id);
    IF v_miss IS NOT NULL THEN
      RAISE EXCEPTION 'Faltan modificadores obligatorios: %', v_miss USING ERRCODE = 'PO001';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_kitchen_ticket_line_guard BEFORE INSERT ON pos.kitchen_ticket_lines
  FOR EACH ROW EXECUTE FUNCTION pos.fn_kitchen_ticket_line_guard();

-- El estado de la comanda sigue al de sus líneas (solo avanza)
CREATE OR REPLACE FUNCTION pos.fn_kitchen_ticket_rollup()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_total integer; v_served integer; v_ready integer; v_active integer; v_new text; v_cur text;
  v_rank constant text[] := ARRAY['queued','preparing','ready','served'];
BEGIN
  SELECT count(*) FILTER (WHERE status <> 'void'), count(*) FILTER (WHERE status = 'served'),
         count(*) FILTER (WHERE status IN ('ready','served')), count(*) FILTER (WHERE status IN ('preparing','ready','served'))
    INTO v_total, v_served, v_ready, v_active
    FROM pos.kitchen_ticket_lines WHERE tenant_id = NEW.tenant_id AND ticket_id = NEW.ticket_id;
  IF v_total = 0 OR v_active = 0 THEN RETURN NULL; END IF;
  v_new := CASE WHEN v_served = v_total THEN 'served' WHEN v_ready = v_total THEN 'ready' ELSE 'preparing' END;
  SELECT status INTO v_cur FROM pos.kitchen_tickets WHERE tenant_id = NEW.tenant_id AND id = NEW.ticket_id;
  IF v_cur <> 'void' AND array_position(v_rank, v_new) > array_position(v_rank, v_cur) THEN
    UPDATE pos.kitchen_tickets SET status = v_new WHERE tenant_id = NEW.tenant_id AND id = NEW.ticket_id;
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_kitchen_ticket_rollup AFTER UPDATE OF status ON pos.kitchen_ticket_lines
  FOR EACH ROW EXECUTE FUNCTION pos.fn_kitchen_ticket_rollup();
