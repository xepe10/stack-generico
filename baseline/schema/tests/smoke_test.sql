-- Pruebas de humo: aislamiento RLS, módulos, FKs compuestas, idempotencia,
-- auditoría, reglas de negocio de referencia (N+1, cierres combinados, LIQ POS), vistas y
-- contabilidad formal acct (partida doble, periodos, reversión, depreciación,
-- prestaciones, IVA, libros SAT), caja chica, POS en vivo y (v2.2) sociedad:
-- aportes, préstamos de socios, distribución de utilidades (reserva legal 5 %,
-- ISR dividendos 5 %), estado de resultados, flujo de caja y razones financieras.
-- (v2.3) RR. HH.: organigrama y descriptores de puesto versionados, expediente,
-- altas/bajas/movimientos con aprobación, vigencias de pago y bandas, turnos,
-- asistencia, vacaciones, permisos, incapacidades y suspensiones, conceptos de
-- pago con cuentas contables, planilla con desglose, provisiones y póliza,
-- evaluaciones de desempeño (6 tipos de respuesta) y clima laboral anónimo con
-- multi-respuesta, huella anti-duplicado y umbral de anonimato.
-- (v2.4) CRM comercial: tipos de cliente, prospecto → cliente → negocio por
-- etapas con historial, cotización v1 → v2 con descuento aprobado, contrato,
-- plan de cobros con CxC, anticipo 50 % con FEL y póliza en pasivo, evento
-- sincronizado con pos.events, personal con viáticos y aprobación, costos
-- directos (kardex, FEL recibida, caja chica), reconocimiento del ingreso,
-- 3 vistas CRM y aislamiento por módulo (crm sin fin) y por negocio.
-- Datos 100 % sintéticos de prueba (negocios "demo-a" y "demo-b").
\set QUIET on
\pset pager off

-- Superusuario: crea negocios y catálogo central
INSERT INTO platform.tenants (id, slug, trade_name, nit, release_channel, status)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','demo-a','Bar Demo A','1234567K','canary','active'),
       ('bbbbbbbb-0000-0000-0000-000000000002','demo-b','Restaurante Demo B',NULL,'stable','active');

INSERT INTO platform.process_catalog (scope, area, process_key, version, title, content_md, status)
VALUES ('core','caja','caja.cierre_turno','v1.0','Cierre de turno','# v1.0','released'),
       ('core','caja','caja.cierre_turno','v1.1','Cierre de turno','# v1.1 canary','released');
INSERT INTO platform.process_releases (channel, process_key, version, previous_version, promoted_by)
VALUES ('stable','caja.cierre_turno','v1.0',NULL,'test'), ('canary','caja.cierre_turno','v1.1','v1.0','test');

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='test_api') THEN
    CREATE ROLE test_api LOGIN IN ROLE erp_api; END IF; END $$;
SET ROLE test_api;

-- ---------------- Tenant A con contexto completo ----------------
SELECT set_config('app.tenant_id','aaaaaaaa-0000-0000-0000-000000000001',false),
       set_config('app.modules','*',false),
       set_config('app.actor_type','agent',false),
       set_config('app.process_version','caja.cierre_turno@v1.1',false) \gset

INSERT INTO platform.branches (id, tenant_id, code, name) VALUES
 ('a0000000-0000-0000-0000-0000000000b1','aaaaaaaa-0000-0000-0000-000000000001','principal','Principal');
INSERT INTO platform.date_attribution_rules (tenant_id, domain, source_system, offset_days, carry_forward_empty, description)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','inv.movements','inventario',-1,true,'Noche N = filtro N+1');

INSERT INTO core.payment_methods (id, tenant_id, code, name, kind) VALUES
 ('a0000000-0000-0000-0000-0000000000c1','aaaaaaaa-0000-0000-0000-000000000001','card','Tarjeta','card');
INSERT INTO bank.bank_accounts (id, tenant_id, account_number, holder_name, purpose) VALUES
 ('a0000000-0000-0000-0000-0000000000d1','aaaaaaaa-0000-0000-0000-000000000001','900000001','DEMO A S.A.','liquidaciones POS');
INSERT INTO pos.terminals (id, tenant_id, branch_id, terminal_code, affiliate_code, settles_to_bank_account_id) VALUES
 ('a0000000-0000-0000-0000-0000000000e1','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','T-001','AFI-TEST','a0000000-0000-0000-0000-0000000000d1');

-- Cierre normal (día 1) y cierre combinado (días 2-3)
INSERT INTO pos.shift_closings (id, tenant_id, branch_id, business_date, covers_from, covers_to, closing_kind,
   reported_card_total, reported_card_tips, reported_cash_gtq, reported_total, system_total, cash_expected, cash_counted, status, source_system, external_id)
VALUES ('a0000000-0000-0000-0000-0000000000f1','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1',
        '2026-11-26','2026-11-26','2026-11-26','single',1100,100,200,1300,1300,200,195,'approved','pos','cierre-1'),
       ('a0000000-0000-0000-0000-0000000000f2','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1',
        '2026-11-28','2026-11-27','2026-11-28','combined',2000,0,0,2000,2000,0,0,'validated','pos','cierre-2');

INSERT INTO pos.card_batches (id, tenant_id, shift_closing_id, terminal_id, batch_number, business_date, base_amount, tip_amount, total_amount)
VALUES ('a0000000-0000-0000-0000-0000000001a1','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000f1',
        'a0000000-0000-0000-0000-0000000000e1','000001','2026-11-26',1000,100,1100);

INSERT INTO bank.movements (id, tenant_id, bank_account_id, posted_date, reference, bank_code, description, credit, movement_type, classification_status, dedupe_key)
VALUES ('a0000000-0000-0000-0000-0000000002a1','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000d1',
        '2026-11-27','R1','L1','AFI-TEST LIQ R1',1032,'card_settlement','auto', platform.content_hash('{"r":1}')),
       ('a0000000-0000-0000-0000-0000000002a2','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000d1',
        '2026-11-27','0','DB','TF: ACH PRONTO',0,'unclassified','pending', platform.content_hash('{"r":2}'));
UPDATE bank.movements SET debit = 500 WHERE id = 'a0000000-0000-0000-0000-0000000002a2';

INSERT INTO bank.card_settlements (tenant_id, bank_account_id, terminal_id, card_batch_id, batch_number, settlement_ref,
   operation_date, bank_date, gross_amount, commission_amount, net_amount, bank_movement_id, status)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000d1','a0000000-0000-0000-0000-0000000000e1',
        'a0000000-0000-0000-0000-0000000001a1','000001','R1','2026-11-26','2026-11-27',1100,68,1032,'a0000000-0000-0000-0000-0000000002a1','pending_approval');

-- Inventario: consumo de la noche 26 (filtro 27) y conteo acumulado 27-28
INSERT INTO inv.locations (id, tenant_id, branch_id, name, external_id, source_system)
VALUES ('a0000000-0000-0000-0000-0000000003a1','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','Barras','7960','inventario');
INSERT INTO inv.counts (tenant_id, location_id, count_date, filter_date, covers_from, covers_to)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000003a1','2026-11-26','2026-11-27','2026-11-26','2026-11-26'),
       ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000003a1','2026-11-28','2026-11-29','2026-11-27','2026-11-28');
INSERT INTO inv.daily_consumption (tenant_id, branch_id, location_id, business_date, family, cost_amount, coverage_status, covered_dates, filter_date)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','a0000000-0000-0000-0000-0000000003a1','2026-11-26','licores',300,'processed','{2026-11-26}','2026-11-27'),
       ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','a0000000-0000-0000-0000-0000000003a1','2026-11-28','licores',500,'accumulated','{2026-11-27,2026-11-28}','2026-11-29');

INSERT INTO inv.categories (id, tenant_id, name, family) VALUES ('a0000000-0000-0000-0000-0000000004a1','aaaaaaaa-0000-0000-0000-000000000001','Tequila','licores');
INSERT INTO inv.products (tenant_id, name, category_id, cost_avg, min_stock) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','Tequila 1','a0000000-0000-0000-0000-0000000004a1',280,2),
 ('aaaaaaaa-0000-0000-0000-000000000001','Tequila 2','a0000000-0000-0000-0000-0000000004a1',300,2),
 ('aaaaaaaa-0000-0000-0000-000000000001','Tequila 3','a0000000-0000-0000-0000-0000000004a1',290,2),
 ('aaaaaaaa-0000-0000-0000-000000000001','Tequila costo error','a0000000-0000-0000-0000-0000000004a1',0.01,2),
 ('aaaaaaaa-0000-0000-0000-000000000001','Sin categoria',NULL,10,NULL);

INSERT INTO fel.documents (tenant_id, direction, authorization_uuid, series, number, dte_type, issue_date, issuer_nit, receiver_nit, net_amount, vat_amount, total)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','issued','11111111-2222-3333-4444-555555555555','S1','1','FACT','2026-11-26','1234567K','CF',1160.714286,139.285714,1300);

\echo '--- 1. Regla N+1:'
SELECT inv.attributed_business_date('2026-11-27','7960') AS noche_para_filtro_27;
\echo '--- 2. get_process (tenant canary -> v1.1):'
SELECT process_key, version FROM platform.get_process('caja.cierre_turno');
\echo '--- 3. Venta y licor diario:'
SELECT fecha, dia, venta_total, costo_licor, pct_costo_licor, estado_venta, estado_licor FROM analytics.v_daily_sales_and_liquor ORDER BY fecha;
\echo '--- 4. Cruce LIQ POS:'
SELECT fecha_operacion, lote, bruto_lote, neto_liq, credito_banco, pct_descuento, resultado FROM analytics.v_pos_settlement_matching;
\echo '--- 5. Pendientes banco:'
SELECT tipo, referencia, monto FROM analytics.v_bank_reconciliation_pending ORDER BY tipo;
\echo '--- 6. Inventario:'
SELECT producto, alertas, severidad FROM analytics.v_inventory_outliers_and_low_stock ORDER BY producto;
\echo '--- 7. FEL vs POS:'
SELECT fecha, venta_pos, fel_total_vigente, diferencia, estado FROM analytics.v_fel_vs_pos_daily ORDER BY fecha;
\echo '--- 8. Auditoría con process_version:'
SELECT table_name, action, process_version FROM platform.audit_log WHERE table_name='shift_closings' ORDER BY id LIMIT 2;


-- =====================================================================
-- CONTABILIDAD FORMAL (acct, v2.0) – tenant A, contexto completo
-- =====================================================================
\echo '--- 10. Contabilidad formal (acct):'
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class, allow_posting) VALUES
 ('a1000000-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','1','ACTIVO','asset',false);
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class, parent_id) VALUES
 ('a1000000-0000-0000-0000-000000000011','aaaaaaaa-0000-0000-0000-000000000001','1.1.01','Caja general','asset','a1000000-0000-0000-0000-000000000001'),
 ('a1000000-0000-0000-0000-000000000013','aaaaaaaa-0000-0000-0000-000000000001','1.1.05','IVA por cobrar (crédito fiscal)','asset','a1000000-0000-0000-0000-000000000001'),
 ('a1000000-0000-0000-0000-000000000014','aaaaaaaa-0000-0000-0000-000000000001','1.2.01','Mobiliario y equipo','asset','a1000000-0000-0000-0000-000000000001');
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class, normal_balance) VALUES
 ('a1000000-0000-0000-0000-000000000015','aaaaaaaa-0000-0000-0000-000000000001','1.2.91','Depreciación acumulada mobiliario','asset','credit');
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class) VALUES
 ('a1000000-0000-0000-0000-000000000021','aaaaaaaa-0000-0000-0000-000000000001','2.1.01','Proveedores','liability'),
 ('a1000000-0000-0000-0000-000000000022','aaaaaaaa-0000-0000-0000-000000000001','2.1.02','IVA por pagar (débito fiscal)','liability'),
 ('a1000000-0000-0000-0000-000000000023','aaaaaaaa-0000-0000-0000-000000000001','2.2.01','Provisión prestaciones laborales','liability'),
 ('a1000000-0000-0000-0000-000000000031','aaaaaaaa-0000-0000-0000-000000000001','3.1.01','Capital','equity'),
 ('a1000000-0000-0000-0000-000000000041','aaaaaaaa-0000-0000-0000-000000000001','4.1.01','Ventas','income'),
 ('a1000000-0000-0000-0000-000000000051','aaaaaaaa-0000-0000-0000-000000000001','5.1.01','Costo de licores','cogs'),
 ('a1000000-0000-0000-0000-000000000061','aaaaaaaa-0000-0000-0000-000000000001','6.1.01','Gasto depreciación','expense'),
 ('a1000000-0000-0000-0000-000000000062','aaaaaaaa-0000-0000-0000-000000000001','6.1.02','Gasto prestaciones laborales','expense');

SELECT acct.seed_guatemala_rates() AS tasas_cargadas;
SELECT acct.open_fiscal_year(2026) AS fy \gset
SELECT id AS p_oct FROM acct.fiscal_periods WHERE fiscal_year_id = :'fy' AND period_no = 10 \gset
SELECT id AS p_nov FROM acct.fiscal_periods WHERE fiscal_year_id = :'fy' AND period_no = 11 \gset

-- Regla automática: FEL emitida -> Caja (total) / Ventas (base) / IVA por pagar (IVA)
INSERT INTO acct.posting_rules (id, tenant_id, rule_code, version, event_type, entry_type, description, status, valid_from, process_key)
VALUES ('a1000000-0000-0000-0000-0000000000a1','aaaaaaaa-0000-0000-0000-000000000001','fel_emitida_contado','v1.0','fel_issued','ingreso',
        'Venta facturada FEL','active','2026-01-01','contabilidad.fel_emitida');
INSERT INTO acct.posting_rule_lines (tenant_id, posting_rule_id, line_no, side, account_id, account_resolver, amount_source) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000a1',1,'debit', NULL,'money_account','total'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000a1',2,'credit','a1000000-0000-0000-0000-000000000041',NULL,'net_amount'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000a1',3,'credit','a1000000-0000-0000-0000-000000000022',NULL,'vat_amount'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000a1',4,'credit','a1000000-0000-0000-0000-000000000041',NULL,'__balance__');

SELECT id AS fel_id, net_amount, vat_amount, total FROM fel.documents WHERE series = 'S1' AND number = '1' \gset
SELECT acct.apply_posting_rule('fel_issued','fel.documents', :'fel_id', '2026-11-26',
         jsonb_build_object('total', :'total'::numeric, 'net_amount', :'net_amount'::numeric, 'vat_amount', :'vat_amount'::numeric,
                            'accounts', jsonb_build_object('money_account','a1000000-0000-0000-0000-000000000011'))) AS je_fel \gset
SELECT acct.post_entry(:'je_fel') AS numero_poliza_fel;
DO $$ BEGIN
  IF (SELECT entry_number FROM acct.journal_entries WHERE source_table = 'fel.documents') <> 1 THEN
    RAISE EXCEPTION 'FALLO: correlativo de póliza'; END IF;
  RAISE NOTICE 'OK póliza cuadrada contabilizada desde regla FEL (correlativo 1)';
END $$;
SELECT acct.apply_posting_rule('fel_issued','fel.documents', :'fel_id', '2026-11-26', '{}'::jsonb) = :'je_fel' AS regla_idempotente;

-- Compra con FEL recibida y su póliza de egreso (manual, agente, tipo egreso)
INSERT INTO core.suppliers (id, tenant_id, name, nit, default_account_id) VALUES
 ('a1000000-0000-0000-0000-0000000000b1','aaaaaaaa-0000-0000-0000-000000000001','Proveedor Demo','7654321','a1000000-0000-0000-0000-000000000051');
INSERT INTO fel.documents (id, tenant_id, direction, authorization_uuid, series, number, dte_type, issue_date, issuer_nit, receiver_nit,
                           net_amount, vat_amount, total, supplier_id)
VALUES ('a1000000-0000-0000-0000-0000000000f2','aaaaaaaa-0000-0000-0000-000000000001','received','99999999-2222-3333-4444-555555555555',
        'P1','10','FACT','2026-11-27','7654321','1234567K',500,60,560,'a1000000-0000-0000-0000-0000000000b1');
INSERT INTO fel.document_lines (tenant_id, document_id, line_no, good_or_service, quantity, description, unit_price, price, taxable_amount, vat_amount, line_total)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000f2',1,'B',1,'Insumo demo',560,560,500,60,560);

INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description, source_table, source_id, fel_document_id)
VALUES ('a1000000-0000-0000-0000-0000000000e2','aaaaaaaa-0000-0000-0000-000000000001','egreso','2026-11-27','Compra insumos FEL P1-10',
        'fel.documents','a1000000-0000-0000-0000-0000000000f2','a1000000-0000-0000-0000-0000000000f2');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit, supplier_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e2',1,'a1000000-0000-0000-0000-000000000051',500,0,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e2',2,'a1000000-0000-0000-0000-000000000013',60,0,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e2',3,'a1000000-0000-0000-0000-000000000021',0,560,'a1000000-0000-0000-0000-0000000000b1');
SELECT acct.post_entry('a1000000-0000-0000-0000-0000000000e2') AS numero_poliza_egreso;

-- ---- Partida doble: rechazos ----
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description)
VALUES ('a1000000-0000-0000-0000-0000000000e3','aaaaaaaa-0000-0000-0000-000000000001','ingreso','2026-11-28','Póliza descuadrada (prueba)');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e3',1,'a1000000-0000-0000-0000-000000000011',100,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e3',2,'a1000000-0000-0000-0000-000000000041',0,90);
DO $$ BEGIN
  PERFORM acct.post_entry('a1000000-0000-0000-0000-0000000000e3');
  RAISE EXCEPTION 'FALLO: se contabilizó una póliza descuadrada';
EXCEPTION WHEN SQLSTATE 'GL001' THEN RAISE NOTICE 'OK póliza descuadrada RECHAZADA (Debe <> Haber)';
END $$;

INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description)
VALUES ('a1000000-0000-0000-0000-0000000000e4','aaaaaaaa-0000-0000-0000-000000000001','ingreso','2026-11-28','Una sola línea (prueba)');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e4',1,'a1000000-0000-0000-0000-000000000011',100,0);
DO $$ BEGIN
  PERFORM acct.post_entry('a1000000-0000-0000-0000-0000000000e4');
  RAISE EXCEPTION 'FALLO: póliza de una línea';
EXCEPTION WHEN SQLSTATE 'GL001' THEN RAISE NOTICE 'OK póliza con menos de 2 líneas RECHAZADA';
END $$;

DO $$ BEGIN
  INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e4',2,'a1000000-0000-0000-0000-000000000001',0,100);
  RAISE EXCEPTION 'FALLO: línea en cuenta de mayor';
EXCEPTION WHEN SQLSTATE 'GL004' THEN RAISE NOTICE 'OK cuenta de mayor (allow_posting=false) no recibe movimientos';
END $$;

DO $$ BEGIN
  INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e4',3,'a1000000-0000-0000-0000-000000000041',50,50);
  RAISE EXCEPTION 'FALLO: línea con Debe y Haber';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK una línea es Debe o Haber, no ambos';
END $$;

-- ---- Inmutabilidad de pólizas contabilizadas ----
DO $$ BEGIN
  UPDATE acct.journal_lines SET debit = 999 WHERE journal_entry_id = 'a1000000-0000-0000-0000-0000000000e2' AND line_no = 1;
  RAISE EXCEPTION 'FALLO: se editó una línea contabilizada';
EXCEPTION WHEN SQLSTATE 'GL003' THEN RAISE NOTICE 'OK editar línea de póliza contabilizada RECHAZADO';
END $$;
DO $$ BEGIN
  DELETE FROM acct.journal_lines WHERE journal_entry_id = 'a1000000-0000-0000-0000-0000000000e2';
  RAISE EXCEPTION 'FALLO: se borraron líneas contabilizadas';
EXCEPTION WHEN SQLSTATE 'GL003' THEN RAISE NOTICE 'OK borrar líneas de póliza contabilizada RECHAZADO';
END $$;
DO $$ BEGIN
  INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e2',9,'a1000000-0000-0000-0000-000000000011',1,0);
  RAISE EXCEPTION 'FALLO: línea nueva en póliza contabilizada';
EXCEPTION WHEN SQLSTATE 'GL003' THEN RAISE NOTICE 'OK agregar línea a póliza contabilizada RECHAZADO';
END $$;
DO $$ BEGIN
  UPDATE acct.journal_entries SET description = 'cambiada', entry_date = '2026-11-29' WHERE id = 'a1000000-0000-0000-0000-0000000000e2';
  RAISE EXCEPTION 'FALLO: se editó una póliza contabilizada';
EXCEPTION WHEN SQLSTATE 'GL003' THEN RAISE NOTICE 'OK editar póliza contabilizada RECHAZADO';
END $$;
DO $$ BEGIN
  DELETE FROM acct.journal_entries WHERE id = 'a1000000-0000-0000-0000-0000000000e2';
  RAISE EXCEPTION 'FALLO: se borró una póliza contabilizada';
EXCEPTION WHEN SQLSTATE 'GL003' THEN RAISE NOTICE 'OK borrar póliza contabilizada RECHAZADO';
END $$;
DO $$ BEGIN
  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description, status)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','ingreso','2026-11-28','directo a posted','posted');
  RAISE EXCEPTION 'FALLO: póliza creada directamente en posted';
EXCEPTION WHEN SQLSTATE 'GL003' THEN RAISE NOTICE 'OK no se crean pólizas directamente contabilizadas';
END $$;

-- ---- Ajuste manual de un agente: requiere aprobación humana ----
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description)
VALUES ('a1000000-0000-0000-0000-0000000000e5','aaaaaaaa-0000-0000-0000-000000000001','ajuste','2026-11-29','Ajuste de prueba');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e5',1,'a1000000-0000-0000-0000-000000000051',25,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e5',2,'a1000000-0000-0000-0000-000000000011',0,25);
DO $$ BEGIN
  PERFORM acct.post_entry('a1000000-0000-0000-0000-0000000000e5');
  RAISE EXCEPTION 'FALLO: ajuste de agente sin aprobación';
EXCEPTION WHEN SQLSTATE 'GL006' THEN RAISE NOTICE 'OK ajuste manual de agente sin aprobación RECHAZADO';
END $$;
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at)
VALUES ('a1000000-0000-0000-0000-0000000000c1','aaaaaaaa-0000-0000-0000-000000000001','post_journal_entry','Ajuste de prueba Q25','approved', now());
UPDATE acct.journal_entries SET approval_request_id = 'a1000000-0000-0000-0000-0000000000c1' WHERE id = 'a1000000-0000-0000-0000-0000000000e5';
SELECT acct.post_entry('a1000000-0000-0000-0000-0000000000e5') AS numero_ajuste_aprobado;

-- ---- Reversión ----
SELECT acct.reverse_entry('a1000000-0000-0000-0000-0000000000e5', '2026-11-30', 'prueba de reversión') AS je_rev \gset
DO $$ BEGIN
  IF (SELECT status FROM acct.journal_entries WHERE id = 'a1000000-0000-0000-0000-0000000000e5') <> 'reversed' THEN
    RAISE EXCEPTION 'FALLO: la original no quedó reversada'; END IF;
  RAISE NOTICE 'OK reversión: original reversada y póliza espejo contabilizada';
END $$;

-- ---- Periodos cerrados ----
SELECT acct.close_period(:'p_oct') AS saldos_octubre;
DO $$ BEGIN
  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','ingreso','2026-10-15','En periodo cerrado');
  RAISE EXCEPTION 'FALLO: póliza en periodo cerrado';
EXCEPTION WHEN SQLSTATE 'GL002' THEN RAISE NOTICE 'OK contabilizar en periodo cerrado RECHAZADO';
END $$;
DO $$ BEGIN
  PERFORM acct.close_period((SELECT id FROM acct.fiscal_periods WHERE period_no = 11));
  RAISE EXCEPTION 'FALLO: cierre con borradores';
EXCEPTION WHEN SQLSTATE 'GL005' THEN RAISE NOTICE 'OK no se cierra un periodo con pólizas en borrador';
END $$;
DO $$ BEGIN
  INSERT INTO acct.journal_entries (tenant_id, entry_type, entry_date, description)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','ingreso','2025-06-01','Sin ejercicio');
  RAISE EXCEPTION 'FALLO: póliza sin periodo';
EXCEPTION WHEN SQLSTATE 'GL002' THEN RAISE NOTICE 'OK fecha sin periodo contable RECHAZADA';
END $$;
-- Limpieza de borradores de prueba (permitido: están en borrador y en periodo abierto)
DELETE FROM acct.journal_entries WHERE id IN ('a1000000-0000-0000-0000-0000000000e3','a1000000-0000-0000-0000-0000000000e4');

-- ---- Activo fijo y depreciación (tasa legal automática 20 %) ----
SELECT set_config('app.actor_type','user',false) \gset
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description)
VALUES ('a1000000-0000-0000-0000-0000000000e6','aaaaaaaa-0000-0000-0000-000000000001','diario','2026-11-02','Aporte de mobiliario (prueba)');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e6',1,'a1000000-0000-0000-0000-000000000014',12000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e6',2,'a1000000-0000-0000-0000-000000000031',0,12000);
SELECT acct.post_entry('a1000000-0000-0000-0000-0000000000e6') AS numero_aporte;
SELECT set_config('app.actor_type','agent',false) \gset
INSERT INTO acct.fixed_assets (id, tenant_id, asset_code, name, asset_class, acquisition_date, in_service_date, historical_cost,
       asset_account_id, accumulated_dep_account_id, expense_account_id, acquisition_entry_id)
VALUES ('a1000000-0000-0000-0000-0000000000d1','aaaaaaaa-0000-0000-0000-000000000001','MOB-001','Mobiliario demo','mobiliario_equipo',
        '2026-11-02','2026-11-02',12000,'a1000000-0000-0000-0000-000000000014','a1000000-0000-0000-0000-000000000015',
        'a1000000-0000-0000-0000-000000000061','a1000000-0000-0000-0000-0000000000e6');
SELECT acct.generate_depreciation(:'p_nov') AS je_dep \gset
SELECT acct.post_entry(:'je_dep') AS numero_depreciacion;
SELECT asset_code, annual_rate_pct, useful_life_months, accumulated_depreciation, net_book_value, status FROM acct.fixed_assets;
DO $$ BEGIN
  IF (SELECT accumulated_depreciation FROM acct.fixed_assets WHERE asset_code = 'MOB-001') <> 200
     OR (SELECT status FROM acct.depreciation_schedules LIMIT 1) <> 'posted' THEN
    RAISE EXCEPTION 'FALLO: depreciación'; END IF;
  RAISE NOTICE 'OK depreciación mensual 20%% anual = Q200 contabilizada y acumulada';
END $$;

-- ---- Provisiones laborales ----
INSERT INTO hr.employees (id, tenant_id, full_name, hire_date, base_salary) VALUES
 ('a1000000-0000-0000-0000-0000000000a9','aaaaaaaa-0000-0000-0000-000000000001','Empleado Demo','2026-01-01',4000);
INSERT INTO hr.payroll_runs (id, tenant_id, period_from, period_to, frequency, status) VALUES
 ('a1000000-0000-0000-0000-0000000000a8','aaaaaaaa-0000-0000-0000-000000000001','2026-11-01','2026-11-30','mensual','approved');
INSERT INTO hr.payroll_lines (tenant_id, payroll_run_id, employee_id, base_salary, incentive_bonus) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000a8','a1000000-0000-0000-0000-0000000000a9',4000,250);
SELECT acct.generate_labor_provisions('a1000000-0000-0000-0000-0000000000a8') AS provisiones_creadas;
SELECT provision_type, base_amount, rate_pct, amount FROM acct.labor_provisions ORDER BY provision_type;
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description, source_table, source_id, payroll_run_id)
VALUES ('a1000000-0000-0000-0000-0000000000e7','aaaaaaaa-0000-0000-0000-000000000001','planilla','2026-11-30','Provisión prestaciones nov-2026',
        'hr.payroll_runs','a1000000-0000-0000-0000-0000000000a8','a1000000-0000-0000-0000-0000000000a8');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit)
SELECT 'aaaaaaaa-0000-0000-0000-000000000001'::uuid,'a1000000-0000-0000-0000-0000000000e7'::uuid, 1,'a1000000-0000-0000-0000-000000000062'::uuid, sum(amount), 0 FROM acct.labor_provisions
UNION ALL
SELECT 'aaaaaaaa-0000-0000-0000-000000000001','a1000000-0000-0000-0000-0000000000e7', 2,'a1000000-0000-0000-0000-000000000023', 0, sum(amount) FROM acct.labor_provisions;
UPDATE acct.labor_provisions SET journal_entry_id = 'a1000000-0000-0000-0000-0000000000e7';
SELECT acct.post_entry('a1000000-0000-0000-0000-0000000000e7') AS numero_planilla;

-- ---- Perfil fiscal y borrador de IVA ----
INSERT INTO acct.tax_profiles (tenant_id, legal_name, nit, vat_regime, isr_regime, iso_applies, valid_from)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','DEMO A S.A.','1234567K','iva_general','isr_sobre_utilidades',true,'2026-01-01');
SELECT acct.prepare_vat_filing('2026-11-01') AS iva_id \gset
SELECT tax_type, form_code, debit_fiscal, credit_fiscal, amount_payable, credit_carryforward_next, due_date, status FROM acct.tax_filings;
DO $$ BEGIN
  IF (SELECT amount_payable FROM acct.tax_filings WHERE tax_type = 'IVA') <> 79.29 THEN RAISE EXCEPTION 'FALLO: IVA a pagar'; END IF;
  RAISE NOTICE 'OK borrador IVA SAT-2237 desde libros (139.29 - 60.00 = 79.29)';
END $$;

-- ---- Vistas contables y legales ----
\echo '--- 11. Balance de Comprobación nov-2026:'
SELECT codigo, cuenta, saldo_inicial, debe, haber, saldo_final, saldo_deudor, saldo_acreedor
  FROM analytics.v_trial_balance WHERE period_id = :'p_nov' ORDER BY codigo;
\echo '--- 12. Balance General al 30-nov-2026:'
SELECT seccion, codigo, cuenta, saldo FROM analytics.v_balance_sheet WHERE period_id = :'p_nov' ORDER BY orden, codigo;
\echo '--- 13. Libro de Ventas SAT:'
SELECT periodo, tipo_dte, serie, numero, nit_cliente, base_gravada, iva_debito_fiscal, total_documento, anulada FROM analytics.v_sat_libro_ventas;
\echo '--- 14. Libro de Compras SAT:'
SELECT periodo, tipo_dte, nit_proveedor, base_bienes, iva_total, credito_fiscal_deducible, iva_no_deducible, retencion_iva, total_documento FROM analytics.v_sat_libro_compras;
\echo '--- 15. Prestaciones por empleado:'
SELECT empleado, saldo_aguinaldo, saldo_bono14, saldo_vacaciones, saldo_indemnizacion, saldo_total, movimientos_sin_contabilizar FROM analytics.v_labor_provisions_balance;
\echo '--- 16. Libro Diario (primeras líneas):'
SELECT poliza, tipo, codigo, debe, haber, origen FROM analytics.v_libro_diario ORDER BY fecha, poliza, linea LIMIT 6;

DO $$ DECLARE v_d numeric; v_c numeric; v_a numeric; v_pp numeric; BEGIN
  SELECT sum(debe), sum(haber) INTO v_d, v_c FROM analytics.v_trial_balance
   WHERE period_id = (SELECT id FROM acct.fiscal_periods WHERE period_no = 11);
  IF v_d <> v_c THEN RAISE EXCEPTION 'FALLO: balance de comprobación descuadrado % vs %', v_d, v_c; END IF;
  SELECT sum(saldo_deudor), sum(saldo_acreedor) INTO v_d, v_c FROM analytics.v_trial_balance
   WHERE period_id = (SELECT id FROM acct.fiscal_periods WHERE period_no = 11);
  IF v_d <> v_c THEN RAISE EXCEPTION 'FALLO: saldos deudores % <> acreedores %', v_d, v_c; END IF;
  SELECT sum(saldo) FILTER (WHERE seccion = 'ACTIVO'), sum(saldo) FILTER (WHERE seccion <> 'ACTIVO') INTO v_a, v_pp
    FROM analytics.v_balance_sheet WHERE period_id = (SELECT id FROM acct.fiscal_periods WHERE period_no = 11);
  IF v_a <> v_pp OR v_a IS NULL THEN RAISE EXCEPTION 'FALLO: Activo % <> Pasivo + Patrimonio %', v_a, v_pp; END IF;
  IF (SELECT saldo_total FROM analytics.v_labor_provisions_balance) <> 1222.00 THEN RAISE EXCEPTION 'FALLO: prestaciones'; END IF;
  RAISE NOTICE 'OK vistas: comprobación cuadra (Q%), Activo = Pasivo + Patrimonio (Q%), prestaciones Q1,222.00', v_d, v_a;
END $$;

-- Acceso por módulo: sin 'acct' no se ve la contabilidad
SELECT set_config('app.modules','fin,fel,hr',false) \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM acct.journal_entries) + (SELECT count(*) FROM analytics.v_trial_balance)
     + (SELECT count(*) FROM acct.labor_provisions) <> 0 THEN
    RAISE EXCEPTION 'FALLO: sin módulo acct se ve contabilidad'; END IF;
  RAISE NOTICE 'OK acct invisible sin el módulo acct';
END $$;
SELECT set_config('app.modules','*',false) \gset
DO $$ BEGIN
  INSERT INTO platform.tenant_agents (tenant_id, name, agent_kind, api_key_prefix, api_key_hash, allowed_modules)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Reservas2','public','pk_test2','hash',ARRAY['acct']);
  RAISE EXCEPTION 'FALLO: agente público con contabilidad';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK agente público sin módulo acct';
END $$;


-- =====================================================================
-- v2.1 – CAJA CHICA FORMAL (fin) – tenant A, contexto completo
-- =====================================================================
\echo '--- 17. Caja chica formal:'
SELECT set_config('app.actor_type','agent',false) \gset
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class) VALUES
 ('a1000000-0000-0000-0000-000000000016','aaaaaaaa-0000-0000-0000-000000000001','1.1.03','Caja chica','asset'),
 ('a1000000-0000-0000-0000-000000000017','aaaaaaaa-0000-0000-0000-000000000001','1.1.02','Bancos','asset'),
 ('a1000000-0000-0000-0000-000000000063','aaaaaaaa-0000-0000-0000-000000000001','6.2.01','Gastos de caja chica','expense'),
 ('a1000000-0000-0000-0000-000000000064','aaaaaaaa-0000-0000-0000-000000000001','6.2.09','Faltantes y sobrantes de caja','expense');
INSERT INTO hr.employees (id, tenant_id, full_name) VALUES
 ('a1000000-0000-0000-0000-0000000000aa','aaaaaaaa-0000-0000-0000-000000000001','Auditor Demo');
INSERT INTO fin.money_accounts (id, tenant_id, name, kind, bank_account_id, custodian_employee_id, ledger_account_id) VALUES
 ('a2000000-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','Banco demo','bank','a0000000-0000-0000-0000-0000000000d1',NULL,'a1000000-0000-0000-0000-000000000017'),
 ('a2000000-0000-0000-0000-000000000002','aaaaaaaa-0000-0000-0000-000000000001','Caja chica demo','petty_cash',NULL,'a1000000-0000-0000-0000-0000000000a9','a1000000-0000-0000-0000-000000000016'),
 ('a2000000-0000-0000-0000-000000000003','aaaaaaaa-0000-0000-0000-000000000001','Efectivo ventas demo','cash_sales',NULL,NULL,'a1000000-0000-0000-0000-000000000011');

DO $$ BEGIN
  INSERT INTO fin.petty_cash_funds (tenant_id, money_account_id, name, imprest_limit) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000003','Fondo inválido',500);
  RAISE EXCEPTION 'FALLO: fondo sobre cuenta de ventas';
EXCEPTION WHEN SQLSTATE 'PC005' THEN RAISE NOTICE 'OK un fondo solo se crea sobre cuentas petty_cash/change_fund/cash_expenses';
END $$;
INSERT INTO fin.petty_cash_funds (id, tenant_id, money_account_id, name, imprest_limit, replenishment_threshold, max_single_voucher,
       replenish_from_account_id, expense_default_account_id)
VALUES ('a2000000-0000-0000-0000-0000000000f1','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000002','Caja chica Barra',
        1000,200,300,'a2000000-0000-0000-0000-000000000001','a1000000-0000-0000-0000-000000000063');

INSERT INTO fin.petty_cash_vouchers (id, tenant_id, fund_id, voucher_date, amount, account_id, description, beneficiary_name) VALUES
 ('a2000000-0000-0000-0000-0000000000b1','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','2026-11-27',150,'a1000000-0000-0000-0000-000000000063','Hielo y limones','Mercado local');
INSERT INTO fin.petty_cash_vouchers (id, tenant_id, fund_id, voucher_date, amount, account_id, description, receipt_type, fel_document_id, is_deductible, supplier_id) VALUES
 ('a2000000-0000-0000-0000-0000000000b2','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','2026-11-27',100,'a1000000-0000-0000-0000-000000000063','Insumo con factura','fel','a1000000-0000-0000-0000-0000000000f2',true,'a1000000-0000-0000-0000-0000000000b1');
DO $$ BEGIN
  IF (SELECT voucher_number FROM fin.petty_cash_vouchers WHERE id = 'a2000000-0000-0000-0000-0000000000b2') <> 2 THEN
    RAISE EXCEPTION 'FALLO: correlativo de vales'; END IF;
  RAISE NOTICE 'OK vales de caja chica con correlativo por fondo';
END $$;
DO $$ BEGIN
  INSERT INTO fin.petty_cash_vouchers (tenant_id, fund_id, amount, account_id, description, beneficiary_name) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1',400,'a1000000-0000-0000-0000-000000000063','Compra grande','X');
  RAISE EXCEPTION 'FALLO: vale sobre el máximo';
EXCEPTION WHEN SQLSTATE 'PC001' THEN RAISE NOTICE 'OK vale mayor al máximo por vale RECHAZADO';
END $$;
DO $$ BEGIN
  INSERT INTO fin.petty_cash_vouchers (tenant_id, fund_id, amount, account_id, description, beneficiary_name, is_deductible) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1',50,'a1000000-0000-0000-0000-000000000063','Sin factura','X',true);
  RAISE EXCEPTION 'FALLO: deducible sin FEL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un vale sin FEL no puede ser deducible';
END $$;
DO $$ BEGIN
  INSERT INTO fin.petty_cash_vouchers (tenant_id, fund_id, amount, account_id, description, receipt_type, fel_document_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1',100,'a1000000-0000-0000-0000-000000000063','Misma factura','fel','a1000000-0000-0000-0000-0000000000f2');
  RAISE EXCEPTION 'FALLO: factura repetida';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK una factura FEL no se paga dos veces con caja chica';
END $$;
INSERT INTO fin.petty_cash_vouchers (id, tenant_id, fund_id, voucher_date, amount, account_id, description, beneficiary_name) VALUES
 ('a2000000-0000-0000-0000-0000000000b3','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','2026-11-28',300,'a1000000-0000-0000-0000-000000000063','Reparación menor','Ferretería'),
 ('a2000000-0000-0000-0000-0000000000b4','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','2026-11-28',300,'a1000000-0000-0000-0000-000000000063','Compra a anular','Proveedor');
DO $$ BEGIN
  INSERT INTO fin.petty_cash_vouchers (tenant_id, fund_id, amount, account_id, description, beneficiary_name) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1',200,'a1000000-0000-0000-0000-000000000063','Excede el fondo','X');
  RAISE EXCEPTION 'FALLO: vales exceden el fondo';
EXCEPTION WHEN SQLSTATE 'PC002' THEN RAISE NOTICE 'OK vales pendientes que exceden el fondo fijo RECHAZADOS';
END $$;
UPDATE fin.petty_cash_vouchers SET status = 'void', void_reason = 'Duplicado' WHERE id = 'a2000000-0000-0000-0000-0000000000b4';
-- recibo simple sin foto no se aprueba
INSERT INTO fin.petty_cash_vouchers (id, tenant_id, fund_id, amount, account_id, description, receipt_type, beneficiary_name) VALUES
 ('a2000000-0000-0000-0000-0000000000b6','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1',20,'a1000000-0000-0000-0000-000000000063','Recibo simple','recibo_simple','Vendedor');
DO $$ BEGIN
  UPDATE fin.petty_cash_vouchers SET status = 'approved' WHERE id = 'a2000000-0000-0000-0000-0000000000b6';
  RAISE EXCEPTION 'FALLO: recibo sin adjunto aprobado';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un recibo simple sin foto/adjunto no se aprueba';
END $$;
INSERT INTO core.attachments (id, tenant_id, kind, storage_uri) VALUES
 ('a2000000-0000-0000-0000-0000000000ad','aaaaaaaa-0000-0000-0000-000000000001','petty_cash_voucher','s3://demo/vale-6.jpg');
UPDATE fin.petty_cash_vouchers SET attachment_id = 'a2000000-0000-0000-0000-0000000000ad' WHERE id = 'a2000000-0000-0000-0000-0000000000b6';
UPDATE fin.petty_cash_vouchers SET status = 'approved' WHERE id = 'a2000000-0000-0000-0000-0000000000b6';
UPDATE fin.petty_cash_vouchers SET status = 'approved' WHERE id IN ('a2000000-0000-0000-0000-0000000000b1','a2000000-0000-0000-0000-0000000000b2','a2000000-0000-0000-0000-0000000000b3');
-- pendientes aprobados = 150+100+300+20 = 570
INSERT INTO fin.petty_cash_vouchers (id, tenant_id, fund_id, voucher_date, amount, account_id, description, beneficiary_name) VALUES
 ('a2000000-0000-0000-0000-0000000000b5','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','2026-11-29',260,'a1000000-0000-0000-0000-000000000063','Insumos de cocina','Despensa');
UPDATE fin.petty_cash_vouchers SET status = 'approved' WHERE id = 'a2000000-0000-0000-0000-0000000000b5';
DO $$ BEGIN
  UPDATE fin.petty_cash_vouchers SET amount = 1 WHERE id = 'a2000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: monto de vale aprobado editado';
EXCEPTION WHEN SQLSTATE 'PC003' THEN RAISE NOTICE 'OK vale aprobado no cambia de monto';
END $$;
SELECT fin.post_petty_cash_voucher('a2000000-0000-0000-0000-0000000000b1') AS txn_vale \gset
DO $$ BEGIN
  IF (SELECT amount FROM fin.transactions WHERE id = (SELECT fin_transaction_id FROM fin.petty_cash_vouchers WHERE id = 'a2000000-0000-0000-0000-0000000000b1')) <> -150
     OR fin.post_petty_cash_voucher('a2000000-0000-0000-0000-0000000000b1') <> (SELECT fin_transaction_id FROM fin.petty_cash_vouchers WHERE id = 'a2000000-0000-0000-0000-0000000000b1') THEN
    RAISE EXCEPTION 'FALLO: transacción del vale'; END IF;
  RAISE NOTICE 'OK vale registrado como egreso de caja (idempotente)';
END $$;

-- ---- Arqueo ----
-- pendientes = 150+100+300+20+260 = 830 -> esperado 170; contado 165 por denominaciones
INSERT INTO fin.petty_cash_counts (id, tenant_id, fund_id, custodian_employee_id, denominations) VALUES
 ('a2000000-0000-0000-0000-0000000000c1','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','a1000000-0000-0000-0000-0000000000a9','{"100":1,"50":1,"10":1,"5":1}');
SELECT counted_cash, unliquidated_vouchers, expected_balance, difference, status FROM fin.petty_cash_counts;
DO $$ BEGIN
  IF (SELECT counted_cash FROM fin.petty_cash_counts) <> 165 OR (SELECT expected_balance FROM fin.petty_cash_counts) <> 170
     OR (SELECT difference FROM fin.petty_cash_counts) <> -5 THEN RAISE EXCEPTION 'FALLO: arqueo'; END IF;
  RAISE NOTICE 'OK arqueo por denominación: contado Q165 vs esperado Q170 = faltante Q5 (columna generada)';
END $$;
DO $$ BEGIN
  INSERT INTO fin.petty_cash_counts (tenant_id, fund_id, custodian_employee_id, counted_cash, denominations) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','a1000000-0000-0000-0000-0000000000a9',999,'{"100":1}');
  RAISE EXCEPTION 'FALLO: arqueo con total que no cuadra con denominaciones';
EXCEPTION WHEN SQLSTATE 'PC006' THEN RAISE NOTICE 'OK arqueo cuyo total no coincide con las denominaciones RECHAZADO';
END $$;
DO $$ BEGIN
  UPDATE fin.petty_cash_counts SET status = 'approved', auditor_employee_id = custodian_employee_id;
  RAISE EXCEPTION 'FALLO: custodio audita su propia caja';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK el auditor no puede ser el custodio (segregación de funciones)';
END $$;
UPDATE fin.petty_cash_counts SET status = 'approved', auditor_employee_id = 'a1000000-0000-0000-0000-0000000000aa';
DO $$ BEGIN
  UPDATE fin.petty_cash_counts SET status = 'adjusted';
  RAISE EXCEPTION 'FALLO: ajuste sin póliza';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK arqueo ajustado exige póliza de ajuste';
END $$;
DO $$ BEGIN
  UPDATE fin.petty_cash_counts SET counted_cash = 170;
  RAISE EXCEPTION 'FALLO: arqueo aprobado editado';
EXCEPTION WHEN SQLSTATE 'PC003' THEN RAISE NOTICE 'OK arqueo aprobado es inmutable';
END $$;
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description, source_table, source_id, approval_request_id) VALUES
 ('a2000000-0000-0000-0000-0000000000e1','aaaaaaaa-0000-0000-0000-000000000001','ajuste','2026-11-29','Faltante de caja chica Q5','fin.petty_cash_counts','a2000000-0000-0000-0000-0000000000c1','a1000000-0000-0000-0000-0000000000c1');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000e1',1,'a1000000-0000-0000-0000-000000000064',5,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000e1',2,'a1000000-0000-0000-0000-000000000016',0,5);
SELECT acct.post_entry('a2000000-0000-0000-0000-0000000000e1') AS numero_ajuste_caja_chica;
UPDATE fin.petty_cash_counts SET status = 'adjusted', journal_entry_id = 'a2000000-0000-0000-0000-0000000000e1';
\echo '--- 18. Estado de caja chica (antes de reponer):'
SELECT fondo, fondo_asignado, vales_pendientes_total, efectivo_teorico, umbral_reposicion, requiere_reposicion,
       ultimo_arqueo_contado, ultimo_arqueo_diferencia, ultimo_arqueo_estado, semaforo FROM analytics.v_petty_cash_status;
DO $$ BEGIN
  IF (SELECT semaforo FROM analytics.v_petty_cash_status) <> 'REPONER' OR NOT (SELECT requiere_reposicion FROM analytics.v_petty_cash_status)
     OR (SELECT efectivo_teorico FROM analytics.v_petty_cash_status) <> 170 THEN RAISE EXCEPTION 'FALLO: vista caja chica'; END IF;
  RAISE NOTICE 'OK v_petty_cash_status: efectivo teórico Q170 <= umbral Q200 -> REPONER';
END $$;

-- ---- Reposición ----
SELECT fin.build_petty_cash_replenishment('a2000000-0000-0000-0000-0000000000f1', '2026-11-30') AS rep_id \gset
DO $$ BEGIN
  IF (SELECT amount_replenished FROM fin.petty_cash_replenishments) <> 830 THEN RAISE EXCEPTION 'FALLO: monto de reposición'; END IF;
  RAISE NOTICE 'OK reposición en borrador arma Q830 con los 5 vales aprobados';
END $$;
DO $$ BEGIN
  UPDATE fin.petty_cash_replenishments SET status = 'approved';
  RAISE EXCEPTION 'FALLO: reposición aprobada sin solicitud de aprobación';
EXCEPTION WHEN check_violation OR SQLSTATE 'PC004' THEN RAISE NOTICE 'OK reposición sin aprobación humana RECHAZADA (mover dinero exige approval_request)';
END $$;
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status) VALUES
 ('a2000000-0000-0000-0000-0000000000a1','aaaaaaaa-0000-0000-0000-000000000001','petty_cash_replenishment','Reponer caja chica Q830','pending');
DO $$ BEGIN
  UPDATE fin.petty_cash_replenishments SET status = 'approved', approval_request_id = 'a2000000-0000-0000-0000-0000000000a1';
  RAISE EXCEPTION 'FALLO: aprobación pendiente aceptada';
EXCEPTION WHEN SQLSTATE 'PC004' THEN RAISE NOTICE 'OK aprobación aún pendiente no autoriza la reposición';
END $$;
UPDATE platform.approval_requests SET status = 'approved', responded_at = now() WHERE id = 'a2000000-0000-0000-0000-0000000000a1';
UPDATE fin.petty_cash_replenishments SET status = 'approved', approval_request_id = 'a2000000-0000-0000-0000-0000000000a1';
DO $$ BEGIN
  UPDATE fin.petty_cash_replenishments SET amount_replenished = 800;
  RAISE EXCEPTION 'FALLO: monto editado tras aprobar';
EXCEPTION WHEN SQLSTATE 'PC003' THEN RAISE NOTICE 'OK monto de reposición aprobada no se edita';
END $$;
DO $$ BEGIN
  UPDATE fin.petty_cash_vouchers SET status = 'void', void_reason = 'x' WHERE id = 'a2000000-0000-0000-0000-0000000000b5';
  RAISE EXCEPTION 'FALLO: vale ligado a reposición anulado';
EXCEPTION WHEN SQLSTATE 'PC004' THEN RAISE NOTICE 'OK vale ligado a reposición no se anula';
END $$;
-- póliza de la reposición: Caja chica / Bancos
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description, source_table, source_id) VALUES
 ('a2000000-0000-0000-0000-0000000000e2','aaaaaaaa-0000-0000-0000-000000000001','egreso','2026-11-30','Reposición caja chica #1','fin.petty_cash_replenishments', :'rep_id');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000e2',1,'a1000000-0000-0000-0000-000000000016',830,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000e2',2,'a1000000-0000-0000-0000-000000000017',0,830);
SELECT acct.post_entry('a2000000-0000-0000-0000-0000000000e2') AS numero_poliza_reposicion;
UPDATE fin.petty_cash_replenishments SET journal_entry_id = 'a2000000-0000-0000-0000-0000000000e2';
SELECT fin.pay_petty_cash_replenishment(:'rep_id') AS txn_ingreso_caja_chica;
DO $$ BEGIN
  IF (SELECT status FROM fin.petty_cash_replenishments) <> 'paid'
     OR (SELECT count(*) FROM fin.petty_cash_vouchers WHERE status = 'liquidated') <> 5
     OR (SELECT count(*) FROM fin.transactions WHERE reference = 'REP-1') <> 2
     OR (SELECT sum(amount) FROM fin.transactions WHERE reference = 'REP-1') <> 0 THEN
    RAISE EXCEPTION 'FALLO: pago de reposición'; END IF;
  RAISE NOTICE 'OK reposición pagada: traslado Q830 en 2 transacciones y 5 vales liquidados';
END $$;
DO $$ BEGIN
  UPDATE fin.petty_cash_vouchers SET description = 'cambio' WHERE id = 'a2000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: vale liquidado editado';
EXCEPTION WHEN SQLSTATE 'PC003' THEN RAISE NOTICE 'OK vale liquidado es inmutable';
END $$;
DO $$ BEGIN
  DELETE FROM fin.petty_cash_vouchers WHERE id = 'a2000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: vale liquidado borrado';
EXCEPTION WHEN SQLSTATE 'PC003' THEN RAISE NOTICE 'OK vale liquidado no se borra';
END $$;
DO $$ BEGIN
  UPDATE fin.petty_cash_replenishments SET notes = 'x';
  RAISE EXCEPTION 'FALLO: reposición pagada editada';
EXCEPTION WHEN SQLSTATE 'PC003' THEN RAISE NOTICE 'OK reposición pagada es inmutable';
END $$;
DO $$ BEGIN
  PERFORM fin.build_petty_cash_replenishment('a2000000-0000-0000-0000-0000000000f1');
  RAISE EXCEPTION 'FALLO: reposición vacía';
EXCEPTION WHEN SQLSTATE 'PC004' THEN RAISE NOTICE 'OK no se crea reposición sin vales aprobados';
END $$;
DO $$ BEGIN
  IF (SELECT semaforo FROM analytics.v_petty_cash_status) <> 'OK' OR (SELECT efectivo_teorico FROM analytics.v_petty_cash_status) <> 1000 THEN
    RAISE EXCEPTION 'FALLO: estado tras reposición: %', (SELECT semaforo FROM analytics.v_petty_cash_status); END IF;
  RAISE NOTICE 'OK tras reponer, el fondo vuelve a Q1,000 y el semáforo a OK';
END $$;

-- =====================================================================
-- v2.1 – POS EN VIVO: mesas, modificadores, combos y comandas
-- =====================================================================
\echo '--- 19. POS en vivo:'
SELECT id AS prod_tequila FROM inv.products WHERE name = 'Tequila 1' \gset
INSERT INTO inv.products (id, tenant_id, name, cost_avg, category_id) VALUES
 ('a3000000-0000-0000-0000-0000000000a1','aaaaaaaa-0000-0000-0000-000000000001','Agua tónica',5,'a0000000-0000-0000-0000-0000000004a1');
INSERT INTO pos.dining_areas (id, tenant_id, branch_id, code, name, area_type) VALUES
 ('a3000000-0000-0000-0000-0000000000d1','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','BARRA','Barra','bar'),
 ('a3000000-0000-0000-0000-0000000000d2','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','TERRAZA','Terraza','terrace');
INSERT INTO pos.tables (id, tenant_id, dining_area_id, code, capacity, status) VALUES
 ('a3000000-0000-0000-0000-0000000000e1','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000d1','B1',2,'available'),
 ('a3000000-0000-0000-0000-0000000000e2','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000d2','T1',4,'available'),
 ('a3000000-0000-0000-0000-0000000000e3','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000d2','T2',4,'disabled');
DO $$ BEGIN
  INSERT INTO pos.tables (tenant_id, dining_area_id, code, capacity) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000d1','B1',2);
  RAISE EXCEPTION 'FALLO: mesa duplicada';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK código de mesa único por salón';
END $$;

-- Menú: ítems, combo y grupos de modificadores
INSERT INTO pos.menu_items (id, tenant_id, pos_item_code, name, category, price, station) VALUES
 ('a3000000-0000-0000-0000-0000000000f1','aaaaaaaa-0000-0000-0000-000000000001','M-001','Margarita','Cocteles',60,'bar'),
 ('a3000000-0000-0000-0000-0000000000f2','aaaaaaaa-0000-0000-0000-000000000001','M-002','Nachos','Cocina',55,'cocina');
INSERT INTO pos.menu_items (id, tenant_id, pos_item_code, name, category, price, item_kind) VALUES
 ('a3000000-0000-0000-0000-0000000000f3','aaaaaaaa-0000-0000-0000-000000000001','C-001','Combo Pareja','Combos',150,'combo');
INSERT INTO pos.menu_combo_items (tenant_id, combo_item_id, component_item_id, quantity, price_share) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f3','a3000000-0000-0000-0000-0000000000f1',2,100),
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f3','a3000000-0000-0000-0000-0000000000f2',1,50);
DO $$ BEGIN
  INSERT INTO pos.menu_combo_items (tenant_id, combo_item_id, component_item_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f1','a3000000-0000-0000-0000-0000000000f2');
  RAISE EXCEPTION 'FALLO: combo sobre ítem simple';
EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK solo los ítems de tipo combo agrupan componentes';
END $$;
DO $$ BEGIN
  INSERT INTO pos.menu_combo_items (tenant_id, combo_item_id, component_item_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f3','a3000000-0000-0000-0000-0000000000f3');
  RAISE EXCEPTION 'FALLO: combo dentro de combo';
EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK un combo no puede contener otro combo';
END $$;
DO $$ BEGIN
  INSERT INTO pos.modifier_groups (tenant_id, code, name, is_required, min_select) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','BAD','Malo',true,0);
  RAISE EXCEPTION 'FALLO: grupo obligatorio con mínimo 0';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK grupo obligatorio exige min_select >= 1';
END $$;
INSERT INTO pos.modifier_groups (id, tenant_id, code, name, min_select, max_select, is_required) VALUES
 ('a3000000-0000-0000-0000-0000000000a2','aaaaaaaa-0000-0000-0000-000000000001','MIXER','Mixer',1,1,true),
 ('a3000000-0000-0000-0000-0000000000a3','aaaaaaaa-0000-0000-0000-000000000001','EXTRAS','Extras',0,2,false);
INSERT INTO pos.modifiers (id, tenant_id, modifier_group_id, code, name, price_delta, product_id, inventory_qty) VALUES
 ('a3000000-0000-0000-0000-0000000000b1','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000a2','TONICA','Tónica',0,'a3000000-0000-0000-0000-0000000000a1',0.2),
 ('a3000000-0000-0000-0000-0000000000b2','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000a2','SODA','Soda',0,NULL,NULL),
 ('a3000000-0000-0000-0000-0000000000b3','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000a3','SHOT','Shot extra',25,:'prod_tequila',0.05);
DO $$ BEGIN
  INSERT INTO pos.modifiers (tenant_id, modifier_group_id, code, name, product_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000a3','MAL','Mal',NULL),
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000a3','MAL2','Mal2','a3000000-0000-0000-0000-0000000000a1');
  RAISE EXCEPTION 'FALLO: modificador con producto sin cantidad';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK modificador con producto exige cantidad de inventario';
END $$;
INSERT INTO pos.menu_item_modifier_groups (tenant_id, menu_item_id, modifier_group_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f1','a3000000-0000-0000-0000-0000000000a2'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f1','a3000000-0000-0000-0000-0000000000a3');
-- Receta de la margarita para costeo teórico
INSERT INTO inv.recipes (id, tenant_id, menu_item_id, name) VALUES ('a3000000-0000-0000-0000-0000000000c1','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000f1','Margarita');
INSERT INTO inv.recipe_lines (tenant_id, recipe_id, product_id, quantity) VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-0000000000c1',:'prod_tequila',0.06);

-- Órdenes: con mesa (table_id), con solo table_label y en mesa deshabilitada
INSERT INTO pos.sales (id, tenant_id, branch_id, business_date, order_time, status, total, table_id, guests) VALUES
 ('a3000000-0000-0000-0000-000000000051','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','2026-11-30',now(),'open',0,'a3000000-0000-0000-0000-0000000000e1',2);
DO $$ BEGIN
  IF (SELECT table_label FROM pos.sales WHERE id = 'a3000000-0000-0000-0000-000000000051') <> 'B1'
     OR (SELECT status FROM pos.tables WHERE id = 'a3000000-0000-0000-0000-0000000000e1') <> 'occupied' THEN
    RAISE EXCEPTION 'FALLO: mesa/label'; END IF;
  RAISE NOTICE 'OK orden con mesa: table_label automático y mesa ocupada';
END $$;
DO $$ BEGIN
  INSERT INTO pos.sales (tenant_id, branch_id, business_date, order_time, status, total, table_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','2026-11-30',now(),'open',0,'a3000000-0000-0000-0000-0000000000e1');
  RAISE EXCEPTION 'FALLO: dos órdenes abiertas en la misma mesa';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK una sola orden abierta por mesa';
END $$;
DO $$ BEGIN
  INSERT INTO pos.sales (tenant_id, branch_id, business_date, order_time, status, total, table_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','2026-11-30',now(),'open',0,'a3000000-0000-0000-0000-0000000000e3');
  RAISE EXCEPTION 'FALLO: orden en mesa deshabilitada';
EXCEPTION WHEN SQLSTATE 'PO002' THEN RAISE NOTICE 'OK mesa deshabilitada no admite órdenes';
END $$;
INSERT INTO pos.sales (id, tenant_id, branch_id, business_date, order_time, status, total, table_label) VALUES
 ('a3000000-0000-0000-0000-000000000052','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','2026-11-30',now(),'closed',215,'Mesa 7');

-- Líneas: margarita x2 (con mixer y shot), margarita sin mixer, nachos, combo con componentes
INSERT INTO pos.sale_lines (id, tenant_id, sale_id, line_no, menu_item_id, description, quantity, unit_price, line_total) VALUES
 ('a3000000-0000-0000-0000-000000000061','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051',1,'a3000000-0000-0000-0000-0000000000f1','Margarita',2,60,120),
 ('a3000000-0000-0000-0000-000000000062','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051',2,'a3000000-0000-0000-0000-0000000000f1','Margarita',1,60,60),
 ('a3000000-0000-0000-0000-000000000063','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051',3,'a3000000-0000-0000-0000-0000000000f2','Nachos',1,55,55),
 ('a3000000-0000-0000-0000-000000000064','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051',4,'a3000000-0000-0000-0000-0000000000f3','Combo Pareja',1,150,150);
INSERT INTO pos.sale_lines (tenant_id, sale_id, line_no, menu_item_id, description, quantity, unit_price, line_total, combo_parent_line_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051',5,'a3000000-0000-0000-0000-0000000000f1','Margarita (combo)',2,0,0,'a3000000-0000-0000-0000-000000000064'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051',6,'a3000000-0000-0000-0000-0000000000f2','Nachos (combo)',1,0,0,'a3000000-0000-0000-0000-000000000064');
INSERT INTO pos.sale_line_modifiers (tenant_id, sale_line_id, modifier_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000061','a3000000-0000-0000-0000-0000000000b1'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000061','a3000000-0000-0000-0000-0000000000b3');
DO $$ BEGIN
  IF (SELECT unit_price_delta FROM pos.sale_line_modifiers WHERE modifier_id = 'a3000000-0000-0000-0000-0000000000b3') <> 25
     OR (SELECT line_delta_total FROM pos.sale_line_modifiers WHERE modifier_id = 'a3000000-0000-0000-0000-0000000000b3') <> 25
     OR (SELECT modifier_name FROM pos.sale_line_modifiers WHERE modifier_id = 'a3000000-0000-0000-0000-0000000000b3') <> 'Shot extra' THEN
    RAISE EXCEPTION 'FALLO: modificador copia precio'; END IF;
  RAISE NOTICE 'OK modificador toma precio y nombre del catálogo; total de línea calculado';
END $$;
DO $$ BEGIN
  INSERT INTO pos.sale_line_modifiers (tenant_id, sale_line_id, modifier_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000061','a3000000-0000-0000-0000-0000000000b2');
  RAISE EXCEPTION 'FALLO: dos mixers';
EXCEPTION WHEN SQLSTATE 'PO001' THEN RAISE NOTICE 'OK se respeta max_select del grupo (un solo mixer)';
END $$;
DO $$ BEGIN
  INSERT INTO pos.sale_line_modifiers (tenant_id, sale_line_id, modifier_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000063','a3000000-0000-0000-0000-0000000000b3');
  RAISE EXCEPTION 'FALLO: modificador en ítem sin ese grupo';
EXCEPTION WHEN SQLSTATE 'PO004' THEN RAISE NOTICE 'OK modificador no permitido para ese ítem RECHAZADO';
END $$;

-- Comandas
INSERT INTO pos.kitchen_tickets (id, tenant_id, sale_id, station) VALUES
 ('a3000000-0000-0000-0000-000000000071','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051','bar');
DO $$ BEGIN
  INSERT INTO pos.kitchen_ticket_lines (tenant_id, ticket_id, sale_id, sale_line_id, quantity) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000071','a3000000-0000-0000-0000-000000000051','a3000000-0000-0000-0000-000000000062',1);
  RAISE EXCEPTION 'FALLO: línea sin mixer enviada';
EXCEPTION WHEN SQLSTATE 'PO001' THEN RAISE NOTICE 'OK no se envía a barra una línea sin sus modificadores obligatorios';
END $$;
DO $$ BEGIN
  INSERT INTO pos.kitchen_ticket_lines (tenant_id, ticket_id, sale_id, sale_line_id, quantity) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000071','a3000000-0000-0000-0000-000000000051','a3000000-0000-0000-0000-000000000061',3);
  RAISE EXCEPTION 'FALLO: se enviaron más unidades de las vendidas';
EXCEPTION WHEN SQLSTATE 'PO003' THEN RAISE NOTICE 'OK no se envían más unidades de las vendidas';
END $$;
DO $$ BEGIN
  INSERT INTO pos.kitchen_ticket_lines (tenant_id, ticket_id, sale_id, sale_line_id, quantity) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000071','a3000000-0000-0000-0000-000000000052','a3000000-0000-0000-0000-000000000061',1);
  RAISE EXCEPTION 'FALLO: línea de otra orden en la comanda';
EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK una comanda solo lleva líneas de su propia orden';
END $$;
INSERT INTO pos.kitchen_ticket_lines (tenant_id, ticket_id, sale_id, sale_line_id, quantity, prep_notes) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000071','a3000000-0000-0000-0000-000000000051','a3000000-0000-0000-0000-000000000061',2,'Sin sal');
UPDATE pos.kitchen_ticket_lines SET status = 'preparing';
DO $$ BEGIN
  IF (SELECT status FROM pos.kitchen_tickets WHERE id = 'a3000000-0000-0000-0000-000000000071') <> 'preparing'
     OR (SELECT started_at FROM pos.kitchen_tickets WHERE id = 'a3000000-0000-0000-0000-000000000071') IS NULL THEN
    RAISE EXCEPTION 'FALLO: comanda en preparación'; END IF;
END $$;
UPDATE pos.kitchen_ticket_lines SET status = 'ready';
UPDATE pos.kitchen_ticket_lines SET status = 'served';
DO $$ BEGIN
  IF (SELECT status FROM pos.kitchen_tickets WHERE id = 'a3000000-0000-0000-0000-000000000071') <> 'served'
     OR (SELECT ready_at FROM pos.kitchen_tickets WHERE id = 'a3000000-0000-0000-0000-000000000071') IS NULL
     OR (SELECT served_at FROM pos.kitchen_tickets WHERE id = 'a3000000-0000-0000-0000-000000000071') IS NULL THEN
    RAISE EXCEPTION 'FALLO: comanda servida'; END IF;
  RAISE NOTICE 'OK comanda de barra: queued -> preparing -> ready -> served con sus marcas de tiempo';
END $$;
DO $$ BEGIN
  UPDATE pos.kitchen_tickets SET status = 'preparing' WHERE id = 'a3000000-0000-0000-0000-000000000071';
  RAISE EXCEPTION 'FALLO: comanda servida reabierta';
EXCEPTION WHEN SQLSTATE 'PO003' THEN RAISE NOTICE 'OK comanda servida no retrocede';
END $$;
DO $$ BEGIN
  INSERT INTO pos.kitchen_tickets (id, tenant_id, sale_id, station, status) VALUES
   ('a3000000-0000-0000-0000-000000000072','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051','cocina','void');
  RAISE EXCEPTION 'FALLO: comanda anulada sin motivo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK comanda anulada exige motivo';
END $$;
DO $$ BEGIN
  INSERT INTO pos.kitchen_tickets (tenant_id, sale_id, station) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000052','cocina');
  RAISE EXCEPTION 'FALLO: comanda en orden cerrada';
EXCEPTION WHEN SQLSTATE 'PO003' THEN RAISE NOTICE 'OK orden cerrada no admite comandas';
END $$;
-- Comanda de cocina con el combo y nachos
INSERT INTO pos.kitchen_tickets (id, tenant_id, sale_id, station) VALUES
 ('a3000000-0000-0000-0000-000000000073','aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000051','cocina');
INSERT INTO pos.kitchen_ticket_lines (tenant_id, ticket_id, sale_id, sale_line_id, quantity) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000073','a3000000-0000-0000-0000-000000000051','a3000000-0000-0000-0000-000000000063',1);
DO $$ BEGIN
  IF (SELECT ticket_no FROM pos.kitchen_tickets WHERE id = 'a3000000-0000-0000-0000-000000000073') <> 2 THEN RAISE EXCEPTION 'FALLO: ticket_no'; END IF;
  RAISE NOTICE 'OK correlativo de comandas por orden';
END $$;
-- Cerrar la orden libera la mesa
UPDATE pos.sales SET status = 'closed', total = 385 WHERE id = 'a3000000-0000-0000-0000-000000000051';
DO $$ BEGIN
  IF (SELECT status FROM pos.tables WHERE id = 'a3000000-0000-0000-0000-0000000000e1') <> 'available' THEN RAISE EXCEPTION 'FALLO: mesa no liberada'; END IF;
  RAISE NOTICE 'OK al cerrar la orden la mesa queda disponible';
END $$;
\echo '--- 20. Mezcla de ítems y modificadores:'
SELECT tipo, item, grupo_modificador, modificador, unidades, ingresos, costo_teorico, margen, margen_pct, pct_lineas_con_modificador FROM analytics.v_pos_item_mix_and_modifiers ORDER BY item, tipo DESC, modificador;
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_pos_item_mix_and_modifiers WHERE tipo = 'ITEM' AND item = 'Margarita';
  IF r.unidades <> 3 OR r.ingresos <> 180 OR r.costo_teorico <> 50.40 THEN RAISE EXCEPTION 'FALLO: mezcla ítem % % %', r.unidades, r.ingresos, r.costo_teorico; END IF;
  SELECT * INTO r FROM analytics.v_pos_item_mix_and_modifiers WHERE tipo = 'MODIFICADOR' AND modificador = 'Shot extra';
  IF r.unidades <> 2 OR r.ingresos <> 50 OR r.costo_teorico <> 28.00 THEN RAISE EXCEPTION 'FALLO: mezcla modificador % % %', r.unidades, r.ingresos, r.costo_teorico; END IF;
  SELECT * INTO r FROM analytics.v_pos_item_mix_and_modifiers WHERE tipo = 'MODIFICADOR' AND modificador = 'Tónica';
  IF r.costo_teorico <> 2.00 OR NOT r.descuenta_inventario THEN RAISE EXCEPTION 'FALLO: costo de tónica'; END IF;
  RAISE NOTICE 'OK vista de mezcla: Margarita 3 uds (componentes del combo excluidos), shot extra Q50 con costo Q28, tónica descuenta inventario';
END $$;

-- Acceso por módulo: sin fin/pos no se ven los datos nuevos
SELECT set_config('app.modules','inv',false) \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM fin.petty_cash_vouchers) + (SELECT count(*) FROM fin.petty_cash_funds) + (SELECT count(*) FROM analytics.v_petty_cash_status)
     + (SELECT count(*) FROM pos.tables) + (SELECT count(*) FROM pos.kitchen_tickets) + (SELECT count(*) FROM pos.modifiers) <> 0 THEN
    RAISE EXCEPTION 'FALLO: módulo inv ve caja chica o POS'; END IF;
  RAISE NOTICE 'OK caja chica y POS en vivo invisibles sin los módulos fin/pos';
END $$;
SELECT set_config('app.modules','*',false) \gset

-- =============================================================================
-- v2.2: sociedad y socios, préstamos de socios, distribución de utilidades y
-- vistas financieras (estado de resultados completo, flujo de caja, índices)
-- =============================================================================
\echo '--- 21. Sociedad: capital, participaciones y cesiones:'
SELECT set_config('app.actor_type','agent',false) \gset
-- Cuentas contables para sociedad, balance clasificado y resultados
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class, pl_group, bs_group) VALUES
 ('a4000000-0000-0000-0000-000000000101','aaaaaaaa-0000-0000-0000-000000000001','1.1.04','Inventarios','asset',NULL,'inventory'),
 ('a4000000-0000-0000-0000-000000000102','aaaaaaaa-0000-0000-0000-000000000001','1.1.06','Cuentas por cobrar','asset',NULL,'receivables'),
 ('a4000000-0000-0000-0000-000000000111','aaaaaaaa-0000-0000-0000-000000000001','2.3.01','Dividendos por pagar','liability','no_operativo','other_current_liability'),
 ('a4000000-0000-0000-0000-000000000112','aaaaaaaa-0000-0000-0000-000000000001','2.3.02','ISR retenido sobre dividendos por pagar','liability','no_operativo','other_current_liability'),
 ('a4000000-0000-0000-0000-000000000113','aaaaaaaa-0000-0000-0000-000000000001','2.4.01','Préstamos de socios','liability','no_operativo','non_current_liability'),
 ('a4000000-0000-0000-0000-000000000121','aaaaaaaa-0000-0000-0000-000000000001','3.1.02','Reserva legal','equity','no_operativo',NULL),
 ('a4000000-0000-0000-0000-000000000122','aaaaaaaa-0000-0000-0000-000000000001','3.2.01','Resultados acumulados','equity','no_operativo',NULL),
 ('a4000000-0000-0000-0000-000000000123','aaaaaaaa-0000-0000-0000-000000000001','3.3.01','Dividendos decretados','equity','utilidades',NULL),
 ('a4000000-0000-0000-0000-000000000131','aaaaaaaa-0000-0000-0000-000000000001','4.1.02','Ventas con tarjeta','income','ventas_tarjeta',NULL),
 ('a4000000-0000-0000-0000-000000000132','aaaaaaaa-0000-0000-0000-000000000001','4.1.03','Ventas en efectivo','income','ventas_efectivo',NULL),
 ('a4000000-0000-0000-0000-000000000133','aaaaaaaa-0000-0000-0000-000000000001','4.1.04','Eventos privados','income','ventas_eventos',NULL),
 ('a4000000-0000-0000-0000-000000000134','aaaaaaaa-0000-0000-0000-000000000001','4.2.01','Intereses ganados','income','financieros',NULL),
 ('a4000000-0000-0000-0000-000000000141','aaaaaaaa-0000-0000-0000-000000000001','5.1.02','Compras de licores','cogs','licores',NULL),
 ('a4000000-0000-0000-0000-000000000142','aaaaaaaa-0000-0000-0000-000000000001','5.1.03','Insumos de cocina','cogs','insumos',NULL),
 ('a4000000-0000-0000-0000-000000000151','aaaaaaaa-0000-0000-0000-000000000001','6.3.01','Sueldos','expense','sueldos',NULL),
 ('a4000000-0000-0000-0000-000000000152','aaaaaaaa-0000-0000-0000-000000000001','6.3.02','Prestaciones','expense','prestaciones',NULL),
 ('a4000000-0000-0000-0000-000000000153','aaaaaaaa-0000-0000-0000-000000000001','6.4.01','Gastos fijos (renta, servicios)','expense','gastos_fijos',NULL),
 ('a4000000-0000-0000-0000-000000000155','aaaaaaaa-0000-0000-0000-000000000001','6.5.01','Gastos financieros','expense','financieros',NULL),
 ('a4000000-0000-0000-0000-000000000156','aaaaaaaa-0000-0000-0000-000000000001','6.6.01','Impuestos (ISR, ISO)','expense','fiscales',NULL);
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class, pl_group, is_deductible) VALUES
 ('a4000000-0000-0000-0000-000000000154','aaaaaaaa-0000-0000-0000-000000000001','6.4.09','Gastos no deducibles','expense','otros_gastos',false);
UPDATE fin.accounts SET bs_group = 'cash' WHERE id IN ('a1000000-0000-0000-0000-000000000011','a1000000-0000-0000-0000-000000000016','a1000000-0000-0000-0000-000000000017');
UPDATE fin.accounts SET bs_group = 'other_current_asset' WHERE id = 'a1000000-0000-0000-0000-000000000013';
UPDATE fin.accounts SET bs_group = 'fixed_asset' WHERE id IN ('a1000000-0000-0000-0000-000000000014','a1000000-0000-0000-0000-000000000015');
UPDATE fin.accounts SET bs_group = 'accounts_payable' WHERE id = 'a1000000-0000-0000-0000-000000000021';
UPDATE fin.accounts SET bs_group = 'other_current_liability' WHERE id IN ('a1000000-0000-0000-0000-000000000022','a1000000-0000-0000-0000-000000000023');
UPDATE fin.accounts SET pl_group = 'no_operativo' WHERE id = 'a1000000-0000-0000-0000-000000000031';
DO $$ BEGIN
  UPDATE fin.accounts SET bs_group = 'inventory' WHERE id = 'a1000000-0000-0000-0000-000000000041';
  RAISE EXCEPTION 'FALLO: bs_group de activo en una cuenta de ingresos';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK el grupo de balance debe ser coherente con la clase de la cuenta';
END $$;

INSERT INTO fin.partners (id, tenant_id, full_name, role, share_pct, valid_from, partner_type, tax_id, shares_held) VALUES
 ('a4000000-0000-0000-0000-0000000000a1','aaaaaaaa-0000-0000-0000-000000000001','Ana Socia','director creativo',50,'2020-01-01','individual','1111111-1',500),
 ('a4000000-0000-0000-0000-0000000000a2','aaaaaaaa-0000-0000-0000-000000000001','Beto Socio','operaciones',30,'2020-01-01','individual','2222222-2',300),
 ('a4000000-0000-0000-0000-0000000000a3','aaaaaaaa-0000-0000-0000-000000000001','Carla Socia','administración y finanzas',20,'2020-01-01','individual','3333333-3',200),
 ('a4000000-0000-0000-0000-0000000000a4','aaaaaaaa-0000-0000-0000-000000000001','Diego Socio nuevo','inversionista',0,'2026-12-15','individual','4444444-4',0);
DO $$ BEGIN
  IF fin.partner_shares_total(DATE '2026-11-30') <> 100 THEN RAISE EXCEPTION 'FALLO: las participaciones no suman 100'; END IF;
  RAISE NOTICE 'OK las participaciones vigentes suman 100 %% (50 / 30 / 20)';
END $$;

-- Aportación de capital en efectivo: borrador -> aprobación humana -> acta -> aplicada
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status) VALUES
 ('a4000000-0000-0000-0000-0000000000c1','aaaaaaaa-0000-0000-0000-000000000001','partner_capital_movement','Aportación de Ana Q50,000','pending');
INSERT INTO fin.partner_capital_movements (id, tenant_id, partner_id, movement_type, movement_date, amount, description, shares_delta) VALUES
 ('a4000000-0000-0000-0000-0000000000b1','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a1','aportacion_efectivo','2026-11-02',50000,'Aportación para remodelación',50);
DO $$ BEGIN
  UPDATE fin.partner_capital_movements SET status = 'approved' WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: aportación aprobada sin solicitud';
EXCEPTION WHEN SQLSTATE 'PS002' THEN RAISE NOTICE 'OK mover capital exige aprobación humana (sin solicitud / pendiente)';
END $$;
DO $$ BEGIN
  UPDATE fin.partner_capital_movements SET status = 'approved', approval_request_id = 'a4000000-0000-0000-0000-0000000000c1'
   WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: aprobación pendiente aceptada';
EXCEPTION WHEN SQLSTATE 'PS002' THEN RAISE NOTICE 'OK una aprobación pendiente no autoriza el aporte';
END $$;
UPDATE platform.approval_requests SET status = 'approved', responded_at = now() WHERE id = 'a4000000-0000-0000-0000-0000000000c1';
UPDATE fin.partner_capital_movements SET status = 'approved', approval_request_id = 'a4000000-0000-0000-0000-0000000000c1'
 WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
DO $$ BEGIN
  UPDATE fin.partner_capital_movements SET status = 'applied' WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: aporte aplicado sin acta';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un aporte aplicado exige acta o documento de respaldo';
END $$;
DO $$ BEGIN
  UPDATE fin.partner_capital_movements SET amount = 1 WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: monto editado tras aprobar';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK movimiento aprobado no cambia de monto';
END $$;
INSERT INTO core.attachments (id, tenant_id, kind, storage_uri) VALUES
 ('a4000000-0000-0000-0000-0000000000f1','aaaaaaaa-0000-0000-0000-000000000001','partner_capital_deed','s3://demo/acta-aporte-1.pdf');
UPDATE fin.partner_capital_movements SET status = 'applied', attachment_id = 'a4000000-0000-0000-0000-0000000000f1', deed_reference = 'Acta 12-2026'
 WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
SELECT fin.record_partner_capital_cash('a4000000-0000-0000-0000-0000000000b1','a2000000-0000-0000-0000-000000000001',
        'a1000000-0000-0000-0000-000000000031') AS txn_aporte \gset
SELECT fin.record_partner_capital_cash('a4000000-0000-0000-0000-0000000000b1','a2000000-0000-0000-0000-000000000001') = :'txn_aporte' AS aporte_idempotente;
DO $$ DECLARE p fin.partners%ROWTYPE; m fin.partner_capital_movements%ROWTYPE; BEGIN
  SELECT * INTO p FROM fin.partners WHERE id = 'a4000000-0000-0000-0000-0000000000a1';
  SELECT * INTO m FROM fin.partner_capital_movements WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  IF p.shares_held <> 550 OR m.share_pct_before <> 50 OR m.applied_at IS NULL
     OR (SELECT amount FROM fin.transactions WHERE id = m.fin_transaction_id) <> 50000
     OR (SELECT partner_id FROM fin.transactions WHERE id = m.fin_transaction_id) <> p.id THEN
    RAISE EXCEPTION 'FALLO: aplicación del aporte'; END IF;
  RAISE NOTICE 'OK aporte de Q50,000 aplicado: +50 cuotas, ingreso ligado a la transacción del socio';
END $$;
DO $$ BEGIN
  UPDATE fin.partner_capital_movements SET description = 'otra' WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: aporte aplicado editable';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK aporte aplicado es inmutable (solo se completan vínculos)';
END $$;
DO $$ BEGIN
  DELETE FROM fin.partner_capital_movements WHERE id = 'a4000000-0000-0000-0000-0000000000b1';
  RAISE EXCEPTION 'FALLO: aporte aplicado borrado';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK aporte aplicado no se borra';
END $$;

-- Aporte en especie y reinversión de utilidades (sin cambiar porcentajes)
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a4000000-0000-0000-0000-0000000000c2','aaaaaaaa-0000-0000-0000-000000000001','partner_capital_movement','Aporte en especie y reinversión','approved', now());
INSERT INTO fin.partner_capital_movements (id, tenant_id, partner_id, movement_type, movement_date, amount, description, status, approval_request_id, approved_at, applied_at, deed_reference) VALUES
 ('a4000000-0000-0000-0000-0000000000b2','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a2','aportacion_especie','2026-11-03',12000,'Mobiliario aportado por Beto','draft',NULL,NULL,NULL,NULL),
 ('a4000000-0000-0000-0000-0000000000b3','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a3','reinversion_utilidades','2026-11-03',3000,'Capitalización de utilidades de Carla','draft',NULL,NULL,NULL,NULL);
UPDATE fin.partner_capital_movements SET status = 'applied', approval_request_id = 'a4000000-0000-0000-0000-0000000000c2', deed_reference = 'Acta 13-2026'
 WHERE id IN ('a4000000-0000-0000-0000-0000000000b2','a4000000-0000-0000-0000-0000000000b3');
DO $$ BEGIN
  IF (SELECT count(*) FROM fin.partner_capital_movements WHERE status = 'applied') <> 3 THEN RAISE EXCEPTION 'FALLO: aportes en especie / reinversión'; END IF;
  RAISE NOTICE 'OK aportación en especie y reinversión de utilidades aplicadas';
END $$;

-- Cesión de participación: Ana cede 10 puntos a Diego (socio nuevo) el 15-dic-2026
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a4000000-0000-0000-0000-0000000000c3','aaaaaaaa-0000-0000-0000-000000000001','partner_capital_movement','Cesión de Ana a Diego 10 %','approved', now());
DO $$ BEGIN
  INSERT INTO fin.partner_capital_movements (tenant_id, partner_id, counterparty_partner_id, movement_type, movement_date, amount, transferred_pct, shares_delta,
         status, approval_request_id, approved_at, applied_at, deed_reference)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a3','a4000000-0000-0000-0000-0000000000a4','cesion_participacion','2026-12-15',0,25,10,
          'draft',NULL,NULL,NULL,NULL);
  UPDATE fin.partner_capital_movements SET status = 'applied', approval_request_id = 'a4000000-0000-0000-0000-0000000000c3', deed_reference = 'Escritura x'
   WHERE movement_type = 'cesion_participacion';
  RAISE EXCEPTION 'FALLO: cesión mayor a la participación del cedente';
EXCEPTION WHEN SQLSTATE 'PS006' THEN RAISE NOTICE 'OK un socio no puede ceder más de lo que tiene (Carla 20 %% no cede 25 %%)';
END $$;
DO $$ BEGIN
  INSERT INTO fin.partner_capital_movements (tenant_id, partner_id, counterparty_partner_id, movement_type, amount, transferred_pct)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a1','a4000000-0000-0000-0000-0000000000a1','cesion_participacion',0,5);
  RAISE EXCEPTION 'FALLO: cesión a sí mismo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK una cesión requiere cedente y cesionario distintos';
END $$;
INSERT INTO fin.partner_capital_movements (id, tenant_id, partner_id, counterparty_partner_id, movement_type, movement_date, amount, transferred_pct, shares_delta, description) VALUES
 ('a4000000-0000-0000-0000-0000000000b4','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a1','a4000000-0000-0000-0000-0000000000a4','cesion_participacion','2026-12-15',20000,10,100,'Cesión de 100 cuotas');
UPDATE fin.partner_capital_movements SET status = 'applied', approval_request_id = 'a4000000-0000-0000-0000-0000000000c3', deed_reference = 'Escritura 45-2026'
 WHERE id = 'a4000000-0000-0000-0000-0000000000b4';
DO $$ BEGIN
  IF (SELECT share_pct FROM fin.partners WHERE id = 'a4000000-0000-0000-0000-0000000000a1') <> 40
     OR (SELECT share_pct FROM fin.partners WHERE id = 'a4000000-0000-0000-0000-0000000000a4') <> 10
     OR (SELECT shares_held FROM fin.partners WHERE id = 'a4000000-0000-0000-0000-0000000000a4') <> 100
     OR (SELECT shares_held FROM fin.partners WHERE id = 'a4000000-0000-0000-0000-0000000000a1') <> 450 THEN
    RAISE EXCEPTION 'FALLO: efecto de la cesión'; END IF;
  IF fin.partner_share_at('a4000000-0000-0000-0000-0000000000a1', DATE '2026-11-30') <> 50
     OR fin.partner_share_at('a4000000-0000-0000-0000-0000000000a4', DATE '2026-11-30') <> 0
     OR fin.partner_share_at('a4000000-0000-0000-0000-0000000000a1', DATE '2026-12-31') <> 40
     OR fin.partner_share_at('a4000000-0000-0000-0000-0000000000a4', DATE '2026-12-31') <> 10 THEN
    RAISE EXCEPTION 'FALLO: participación histórica por fecha'; END IF;
  IF fin.partner_shares_total(DATE '2026-11-30') <> 100 OR fin.partner_shares_total(DATE '2026-12-31') <> 100 THEN
    RAISE EXCEPTION 'FALLO: total de participaciones tras la cesión'; END IF;
  RAISE NOTICE 'OK cesión: Ana 50 %% -> 40 %%, Diego 0 -> 10 %%; el historial por fecha se reconstruye y siempre suma 100';
END $$;

\echo '--- 22. Préstamos y cuenta corriente de socios:'
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status) VALUES
 ('a4000000-0000-0000-0000-0000000000c4','aaaaaaaa-0000-0000-0000-000000000001','partner_loan','Préstamo de Beto Q10,000 al 12 %','pending');
INSERT INTO fin.partner_loans (id, tenant_id, partner_id, loan_kind, reference, description, principal_amount, start_date, due_date, interest_rate_pct) VALUES
 ('a4000000-0000-0000-0000-0000000000d1','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a2','partner_to_company','PREST-1','Préstamo de Beto a la sociedad',10000,'2026-11-01','2027-11-01',12);
DO $$ BEGIN
  UPDATE fin.partner_loans SET status = 'active', approval_request_id = 'a4000000-0000-0000-0000-0000000000c4' WHERE id = 'a4000000-0000-0000-0000-0000000000d1';
  RAISE EXCEPTION 'FALLO: préstamo activado con aprobación pendiente';
EXCEPTION WHEN SQLSTATE 'PS002' THEN RAISE NOTICE 'OK un préstamo de socio exige aprobación humana aprobada';
END $$;
DO $$ BEGIN
  INSERT INTO fin.partner_loan_movements (tenant_id, loan_id, movement_type, movement_date, amount)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d1','desembolso','2026-11-01',10000);
  RAISE EXCEPTION 'FALLO: movimiento en préstamo no activo';
EXCEPTION WHEN SQLSTATE 'PS005' THEN RAISE NOTICE 'OK solo un préstamo activo recibe movimientos';
END $$;
UPDATE platform.approval_requests SET status = 'approved', responded_at = now() WHERE id = 'a4000000-0000-0000-0000-0000000000c4';
UPDATE fin.partner_loans SET status = 'active', approval_request_id = 'a4000000-0000-0000-0000-0000000000c4' WHERE id = 'a4000000-0000-0000-0000-0000000000d1';
INSERT INTO fin.partner_loan_movements (id, tenant_id, loan_id, movement_type, movement_date, amount, description) VALUES
 ('a4000000-0000-0000-0000-0000000000e1','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d1','desembolso','2026-11-01',10000,'Desembolso del préstamo');
SELECT fin.record_partner_loan_cash('a4000000-0000-0000-0000-0000000000e1','a2000000-0000-0000-0000-000000000001','a4000000-0000-0000-0000-000000000113') AS txn_prestamo;
DO $$ BEGIN
  IF (SELECT principal_balance FROM fin.partner_loans WHERE id = 'a4000000-0000-0000-0000-0000000000d1') <> 10000
     OR (SELECT amount FROM fin.transactions WHERE reference = 'PSL-a4000000') <> 10000 THEN
    RAISE EXCEPTION 'FALLO: desembolso'; END IF;
  RAISE NOTICE 'OK desembolso Q10,000: saldo de capital 10,000 y entrada de efectivo en el libro';
END $$;
DO $$ BEGIN
  UPDATE fin.partner_loans SET principal_balance = 1 WHERE id = 'a4000000-0000-0000-0000-0000000000d1';
  RAISE EXCEPTION 'FALLO: saldo editado a mano';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK los saldos del préstamo los calcula la base de datos';
END $$;
-- Interés simple 12 % anual, 30 días: 10,000 x 0.12 x 30 / 365 = 98.63
SELECT fin.accrue_partner_loan_interest('a4000000-0000-0000-0000-0000000000d1', DATE '2026-12-01') AS mov_interes \gset
DO $$ BEGIN
  IF (SELECT interest_balance FROM fin.partner_loans WHERE id = 'a4000000-0000-0000-0000-0000000000d1') <> 98.63 THEN
    RAISE EXCEPTION 'FALLO: interés devengado'; END IF;
  IF fin.accrue_partner_loan_interest('a4000000-0000-0000-0000-0000000000d1', DATE '2026-12-01') IS NOT NULL THEN
    RAISE EXCEPTION 'FALLO: devengo repetido'; END IF;
  RAISE NOTICE 'OK interés devengado Q98.63 (12 %% anual, 30 días) y el devengo no se repite';
END $$;
INSERT INTO fin.partner_loan_movements (id, tenant_id, loan_id, movement_type, movement_date, amount) VALUES
 ('a4000000-0000-0000-0000-0000000000e2','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d1','pago_interes','2026-12-01',98.63),
 ('a4000000-0000-0000-0000-0000000000e3','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d1','abono_capital','2026-12-02',4000);
SELECT fin.record_partner_loan_cash('a4000000-0000-0000-0000-0000000000e2','a2000000-0000-0000-0000-000000000001','a4000000-0000-0000-0000-000000000113') AS txn_pago_interes;
SELECT fin.record_partner_loan_cash('a4000000-0000-0000-0000-0000000000e3','a2000000-0000-0000-0000-000000000001','a4000000-0000-0000-0000-000000000113') AS txn_abono;
DO $$ BEGIN
  IF (SELECT principal_balance FROM fin.partner_loans WHERE id = 'a4000000-0000-0000-0000-0000000000d1') <> 6000
     OR (SELECT interest_balance FROM fin.partner_loans WHERE id = 'a4000000-0000-0000-0000-0000000000d1') <> 0 THEN
    RAISE EXCEPTION 'FALLO: saldos tras abonos'; END IF;
  RAISE NOTICE 'OK pago de interés y abono de Q4,000: saldo de capital Q6,000';
END $$;
DO $$ BEGIN
  INSERT INTO fin.partner_loan_movements (tenant_id, loan_id, movement_type, movement_date, amount)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d1','abono_capital','2026-12-03',7000);
  RAISE EXCEPTION 'FALLO: abono mayor al saldo';
EXCEPTION WHEN SQLSTATE 'PS005' THEN RAISE NOTICE 'OK un abono no puede exceder el saldo de capital';
END $$;
DO $$ BEGIN
  UPDATE fin.partner_loan_movements SET amount = 1 WHERE id = 'a4000000-0000-0000-0000-0000000000e3';
  RAISE EXCEPTION 'FALLO: movimiento contabilizado editable';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK movimiento contabilizado es inmutable (se anula con motivo)';
END $$;
-- Gasto pagado por un socio y su reembolso (no requiere aprobación para originarse)
INSERT INTO fin.partner_loans (id, tenant_id, partner_id, loan_kind, reference, description, principal_amount, start_date, status) VALUES
 ('a4000000-0000-0000-0000-0000000000d2','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a3','expense_reimbursement','REEMB-1','Hielo pagado por Carla',350,'2026-12-01','active');
INSERT INTO fin.partner_loan_movements (id, tenant_id, loan_id, movement_type, movement_date, amount, description, account_id) VALUES
 ('a4000000-0000-0000-0000-0000000000e4','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d2','gasto_pagado','2026-12-01',350,'Hielo para el evento','a1000000-0000-0000-0000-000000000063');
DO $$ BEGIN
  INSERT INTO fin.partner_loan_movements (tenant_id, loan_id, movement_type, movement_date, amount)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d2','devengo_interes','2026-12-02',1);
  RAISE EXCEPTION 'FALLO: interés en reembolso';
EXCEPTION WHEN SQLSTATE 'PS005' THEN RAISE NOTICE 'OK un reembolso de gastos no devenga interés';
END $$;
INSERT INTO fin.partner_loan_movements (id, tenant_id, loan_id, movement_type, movement_date, amount) VALUES
 ('a4000000-0000-0000-0000-0000000000e5','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d2','abono_capital','2026-12-04',350);
SELECT fin.record_partner_loan_cash('a4000000-0000-0000-0000-0000000000e5','a2000000-0000-0000-0000-000000000001','a4000000-0000-0000-0000-000000000113') AS txn_reembolso;
DO $$ BEGIN
  IF (SELECT status FROM fin.partner_loans WHERE id = 'a4000000-0000-0000-0000-0000000000d2') <> 'settled' THEN
    RAISE EXCEPTION 'FALLO: reembolso saldado'; END IF;
  RAISE NOTICE 'OK gasto pagado por Carla (Q350) reembolsado: préstamo saldado automáticamente';
END $$;
-- La sociedad le presta a Ana (cuenta por cobrar al socio)
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a4000000-0000-0000-0000-0000000000c5','aaaaaaaa-0000-0000-0000-000000000001','partner_loan','Préstamo a Ana Q2,000','approved', now());
INSERT INTO fin.partner_loans (id, tenant_id, partner_id, loan_kind, reference, principal_amount, start_date, status, approval_request_id) VALUES
 ('a4000000-0000-0000-0000-0000000000d3','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000a1','company_to_partner','PREST-2',2000,'2026-12-03','active','a4000000-0000-0000-0000-0000000000c5');
INSERT INTO fin.partner_loan_movements (id, tenant_id, loan_id, movement_type, movement_date, amount) VALUES
 ('a4000000-0000-0000-0000-0000000000e6','aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000d3','desembolso','2026-12-03',2000);
SELECT fin.record_partner_loan_cash('a4000000-0000-0000-0000-0000000000e6','a2000000-0000-0000-0000-000000000001') AS txn_prestamo_a_socio;
DO $$ BEGIN
  IF (SELECT amount FROM fin.transactions WHERE reference = 'PSL-a4000000' AND description = 'desembolso préstamo de socio') <> -2000 THEN
    RAISE EXCEPTION 'FALLO: salida de efectivo del préstamo a socio'; END IF;
  RAISE NOTICE 'OK préstamo de la sociedad a Ana: salida de efectivo y cuenta por cobrar al socio';
END $$;

\echo '--- 23. Distribución de utilidades (reserva legal 5 %, ISR dividendos 5 %):'
DO $$ BEGIN
  IF acct.statutory_rate('reserva_legal') <> 5 OR acct.statutory_rate('isr_dividendos') <> 5 THEN
    RAISE EXCEPTION 'FALLO: tasas de reserva legal e ISR dividendos'; END IF;
  RAISE NOTICE 'OK acct.statutory_rates trae reserva legal 5 %% e ISR sobre dividendos 5 %% (configurables por negocio)';
END $$;
DO $$ BEGIN
  INSERT INTO fin.partners (tenant_id, full_name, share_pct, valid_from) VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Socio de más',5,'2020-01-01');
  PERFORM fin.build_distribution_run(DATE '2026-01-01', DATE '2026-11-30', 'year', 100000);
  RAISE EXCEPTION 'FALLO: corrida con participaciones que no suman 100';
EXCEPTION WHEN SQLSTATE 'PS001' THEN RAISE NOTICE 'OK no se calcula una distribución si las participaciones no suman 100 %%';
END $$;
DO $$ BEGIN
  PERFORM fin.build_distribution_run(DATE '2026-01-01', DATE '2026-11-30', 'year', 0);
  RAISE EXCEPTION 'FALLO: corrida sin utilidad';
EXCEPTION WHEN SQLSTATE 'PS004' THEN RAISE NOTICE 'OK sin utilidad neta no hay distribución';
END $$;
-- La utilidad del ledger de noviembre coincide con el estado de resultados contable
DO $$ BEGIN
  IF fin.ledger_net_profit(DATE '2026-11-01', DATE '2026-11-30')
     <> (SELECT utilidad_neta FROM analytics.v_income_statement_full WHERE base = 'CONTABLE' AND mes = DATE '2026-11-01') THEN
    RAISE EXCEPTION 'FALLO: utilidad del ledger vs estado de resultados contable'; END IF;
  RAISE NOTICE 'OK la utilidad neta del ledger coincide con v_income_statement_full (base contable)';
END $$;

-- Corrida del ejercicio: utilidad Q100,000; reserva 5 %; retiene 20 %; 3 socios vigentes al 30-nov (50 / 30 / 20)
SELECT fin.build_distribution_run(DATE '2026-01-01', DATE '2026-11-30', 'year', 100000, 20) AS run1 \gset
DO $$ DECLARE r fin.distribution_runs%ROWTYPE; BEGIN
  SELECT * INTO r FROM fin.distribution_runs WHERE run_number = 1;
  IF r.legal_reserve_amount <> 5000 OR r.distributable_amount <> 76000 OR r.retained_amount <> 19000
     OR r.legal_reserve_pct <> 5 OR r.dividend_isr_pct <> 5 OR r.cutoff_date <> DATE '2026-11-30' OR r.status <> 'draft' THEN
    RAISE EXCEPTION 'FALLO: cálculo de la corrida % % % ', r.legal_reserve_amount, r.distributable_amount, r.retained_amount; END IF;
  IF (SELECT count(*) FROM fin.distribution_lines WHERE run_id = r.id) <> 3
     OR (SELECT sum(gross_amount) FROM fin.distribution_lines WHERE run_id = r.id) <> 76000
     OR (SELECT sum(isr_withheld_amount) FROM fin.distribution_lines WHERE run_id = r.id) <> 3800
     OR (SELECT sum(net_amount) FROM fin.distribution_lines WHERE run_id = r.id) <> 72200
     OR (SELECT gross_amount FROM fin.distribution_lines WHERE run_id = r.id AND partner_id = 'a4000000-0000-0000-0000-0000000000a1') <> 38000
     OR (SELECT net_amount FROM fin.distribution_lines WHERE run_id = r.id AND partner_id = 'a4000000-0000-0000-0000-0000000000a1') <> 36100
     OR (SELECT net_amount FROM fin.distribution_lines WHERE run_id = r.id AND partner_id = 'a4000000-0000-0000-0000-0000000000a2') <> 21660
     OR (SELECT net_amount FROM fin.distribution_lines WHERE run_id = r.id AND partner_id = 'a4000000-0000-0000-0000-0000000000a3') <> 14440 THEN
    RAISE EXCEPTION 'FALLO: líneas por socio'; END IF;
  RAISE NOTICE 'OK corrida: utilidad 100,000 - reserva 5,000 (5 %%) - retenido 19,000 = 76,000 a distribuir; ISR 5 %% = 3,800; neto 72,200';
END $$;
DO $$ BEGIN
  IF (SELECT count(*) FROM fin.profit_distributions WHERE distribution_run_id IS NOT NULL AND status = 'calculated') <> 3 THEN
    RAISE EXCEPTION 'FALLO: sincronización con fin.profit_distributions'; END IF;
  RAISE NOTICE 'OK las líneas se reflejan en fin.profit_distributions (compatibilidad con reportes anteriores)';
END $$;
DO $$ BEGIN
  PERFORM fin.build_distribution_run(DATE '2026-01-01', DATE '2026-11-30', 'year', 50000);
  RAISE EXCEPTION 'FALLO: segunda corrida del mismo periodo';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK una sola corrida vigente por periodo';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_lines SET gross_amount = gross_amount + 1 WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a1' AND run_id = (SELECT id FROM fin.distribution_runs WHERE run_number = 1);
  UPDATE fin.distribution_runs SET status = 'approved' WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: aprobación con líneas que no suman';
EXCEPTION WHEN SQLSTATE 'PS002' THEN RAISE NOTICE 'OK aprobar la distribución exige aprobación humana';
END $$;
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a4000000-0000-0000-0000-0000000000c6','aaaaaaaa-0000-0000-0000-000000000001','profit_distribution','Distribuir Q76,000 a socios','approved', now());
DO $$ BEGIN
  UPDATE fin.distribution_lines SET gross_amount = gross_amount + 1 WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a1' AND run_id = (SELECT id FROM fin.distribution_runs WHERE run_number = 1);
  UPDATE fin.distribution_runs SET status = 'approved', approval_request_id = 'a4000000-0000-0000-0000-0000000000c6', assembly_reference = 'Asamblea 3-2026' WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: aprobación con líneas que no suman';
EXCEPTION WHEN SQLSTATE 'PS004' THEN RAISE NOTICE 'OK las líneas por socio deben sumar exactamente lo distribuible';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_runs SET status = 'approved', approval_request_id = 'a4000000-0000-0000-0000-0000000000c6' WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: dividendos sin acta de asamblea';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK los dividendos exigen acta de asamblea (assembly_reference o adjunto)';
END $$;
UPDATE fin.distribution_runs SET status = 'approved', approval_request_id = 'a4000000-0000-0000-0000-0000000000c6', assembly_reference = 'Asamblea 3-2026' WHERE run_number = 1;
DO $$ BEGIN
  IF (SELECT status FROM fin.distribution_runs WHERE run_number = 1) <> 'approved'
     OR (SELECT count(*) FROM fin.profit_distributions WHERE distribution_run_id IS NOT NULL AND status = 'approved') <> 3 THEN
    RAISE EXCEPTION 'FALLO: corrida aprobada'; END IF;
  RAISE NOTICE 'OK corrida aprobada con aprobación humana y acta (profit_distributions queda aprobado)';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_runs SET net_profit = 200000 WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: utilidad editada tras aprobar';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK corrida aprobada no cambia utilidad, reserva ni retención';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_lines SET gross_amount = 1 WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a2';
  RAISE EXCEPTION 'FALLO: línea editada tras aprobar';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK las líneas de una corrida aprobada no se editan';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_runs SET status = 'paid' WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: corrida marcada pagada a mano';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK el estado partial/paid solo se alcanza pagando las líneas';
END $$;

-- Póliza de aplicación (borrador) y contabilización
SELECT fin.build_distribution_journal(:'run1', jsonb_build_object(
         'retained_earnings','a4000000-0000-0000-0000-000000000122','legal_reserve','a4000000-0000-0000-0000-000000000121',
         'dividends_payable','a4000000-0000-0000-0000-000000000111','isr_dividends_payable','a4000000-0000-0000-0000-000000000112'),
       DATE '2026-12-05') AS je_dist \gset
SELECT acct.post_entry(:'je_dist') AS numero_poliza_distribucion;
DO $$ DECLARE d numeric; c numeric; BEGIN
  SELECT total_debit_gtq, total_credit_gtq INTO d, c FROM acct.journal_entries WHERE id = (SELECT journal_entry_id FROM fin.distribution_runs WHERE run_number = 1);
  IF d <> 81000 OR c <> 81000 THEN RAISE EXCEPTION 'FALLO: póliza de distribución % %', d, c; END IF;
  IF (SELECT sum(credit_gtq) FROM acct.journal_lines WHERE journal_entry_id = (SELECT journal_entry_id FROM fin.distribution_runs WHERE run_number = 1)
        AND account_id = 'a4000000-0000-0000-0000-000000000121') <> 5000
     OR (SELECT sum(credit_gtq) FROM acct.journal_lines WHERE journal_entry_id = (SELECT journal_entry_id FROM fin.distribution_runs WHERE run_number = 1)
        AND account_id = 'a4000000-0000-0000-0000-000000000112') <> 3800 THEN RAISE EXCEPTION 'FALLO: líneas de reserva o ISR'; END IF;
  RAISE NOTICE 'OK póliza cuadrada Debe 81,000 = Haber 81,000 (reserva legal 5,000; dividendos netos 72,200; ISR 3,800)';
END $$;

-- Pagos por socio
DO $$ BEGIN
  PERFORM fin.pay_distribution_line((SELECT id FROM fin.distribution_lines WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a1'),
          'a2000000-0000-0000-0000-000000000001', DATE '2026-12-10');
END $$;
DO $$ BEGIN
  IF (SELECT status FROM fin.distribution_runs WHERE run_number = 1) <> 'partial'
     OR (SELECT amount FROM fin.transactions WHERE reference LIKE 'DIV-1-%' AND partner_id = 'a4000000-0000-0000-0000-0000000000a1') <> -36100
     OR (SELECT status FROM fin.profit_distributions WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a1' AND distribution_run_id IS NOT NULL) <> 'paid' THEN
    RAISE EXCEPTION 'FALLO: pago parcial'; END IF;
  RAISE NOTICE 'OK pago a Ana (neto Q36,100): la corrida queda en estado partial';
END $$;
DO $$ BEGIN
  PERFORM fin.pay_distribution_line((SELECT id FROM fin.distribution_lines WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a1'),
          'a2000000-0000-0000-0000-000000000001');
  RAISE EXCEPTION 'FALLO: doble pago';
EXCEPTION WHEN SQLSTATE 'PS004' THEN RAISE NOTICE 'OK una línea pagada no se paga dos veces';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_runs SET status = 'void', void_reason = 'x' WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: anulada con pagos';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK una corrida con pagos realizados no se anula';
END $$;
DO $$ DECLARE r record; BEGIN
  FOR r IN SELECT id FROM fin.distribution_lines WHERE status = 'pending' LOOP
    PERFORM fin.pay_distribution_line(r.id, 'a2000000-0000-0000-0000-000000000001', DATE '2026-12-10');
  END LOOP;
END $$;
DO $$ BEGIN
  IF (SELECT status FROM fin.distribution_runs WHERE run_number = 1) <> 'paid'
     OR (SELECT paid_at FROM fin.distribution_runs WHERE run_number = 1) IS NULL
     OR (SELECT -sum(amount) FROM fin.transactions WHERE reference LIKE 'DIV-1-%') <> 72200
     OR (SELECT sum(paid_amount) FROM fin.profit_distributions WHERE distribution_run_id IS NOT NULL) <> 76000 THEN
    RAISE EXCEPTION 'FALLO: corrida pagada'; END IF;
  RAISE NOTICE 'OK corrida pagada: Q72,200 netos en 3 pagos (ISR retenido Q3,800 por enterar)';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_runs SET net_profit = 1 WHERE run_number = 1;
  RAISE EXCEPTION 'FALLO: corrida pagada editable';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK corrida pagada es inmutable';
END $$;
DO $$ BEGIN
  UPDATE fin.distribution_lines SET status = 'pending', paid_at = NULL, fin_transaction_id = NULL WHERE partner_id = 'a4000000-0000-0000-0000-0000000000a2';
  RAISE EXCEPTION 'FALLO: línea pagada editable';
EXCEPTION WHEN SQLSTATE 'PS003' THEN RAISE NOTICE 'OK línea pagada es inmutable';
END $$;

-- Segunda corrida (diciembre): la reserva legal se configura por negocio (10 %) y ya participa Diego
INSERT INTO acct.statutory_rates (tenant_id, rate_code, category, rate_pct, valid_from, legal_basis)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','reserva_legal','other',10,'2026-12-01','Política interna: 10 %');
SELECT fin.build_distribution_run(DATE '2026-12-01', DATE '2026-12-31', 'month', 10000, 0) AS run2 \gset
DO $$ DECLARE r fin.distribution_runs%ROWTYPE; BEGIN
  SELECT * INTO r FROM fin.distribution_runs WHERE run_number = 2;
  IF r.legal_reserve_pct <> 10 OR r.legal_reserve_amount <> 1000 OR r.distributable_amount <> 9000 OR r.dividend_isr_pct <> 5
     OR (SELECT count(*) FROM fin.distribution_lines WHERE run_id = r.id) <> 4
     OR (SELECT gross_amount FROM fin.distribution_lines WHERE run_id = r.id AND partner_id = 'a4000000-0000-0000-0000-0000000000a4') <> 900 THEN
    RAISE EXCEPTION 'FALLO: corrida de diciembre'; END IF;
  RAISE NOTICE 'OK reserva legal configurable por negocio (10 %%) y participación vigente al 31-dic con 4 socios (Diego 10 %% = Q900)';
END $$;
DO $$ BEGIN
  PERFORM fin.pay_distribution_line((SELECT id FROM fin.distribution_lines WHERE run_id = (SELECT id FROM fin.distribution_runs WHERE run_number = 2) LIMIT 1),
          'a2000000-0000-0000-0000-000000000001');
  RAISE EXCEPTION 'FALLO: pago de una corrida en borrador';
EXCEPTION WHEN SQLSTATE 'PS004' THEN RAISE NOTICE 'OK no se paga una corrida que no está aprobada';
END $$;
UPDATE fin.distribution_runs SET status = 'void', void_reason = 'Prueba: se recalculará' WHERE run_number = 2;
DO $$ BEGIN
  IF (SELECT count(*) FROM fin.distribution_lines WHERE run_id = (SELECT id FROM fin.distribution_runs WHERE run_number = 2) AND status <> 'void') <> 0
     OR (SELECT count(*) FROM fin.profit_distributions WHERE period_from = DATE '2026-12-01') <> 0 THEN
    RAISE EXCEPTION 'FALLO: anulación de la corrida'; END IF;
  RAISE NOTICE 'OK anular una corrida sin pagos anula sus líneas y limpia profit_distributions';
END $$;

\echo '--- 24. Socios: capital, dividendos y cuenta corriente:'
SELECT socio, participacion_vigente_pct, capital_aportado_neto, utilidades_asignadas, dividendos_netos_pagados, dividendos_pendientes_por_pagar,
       isr_retenido, saldo_a_favor_del_socio, saldo_por_cobrar_al_socio, saldo_cuenta_corriente
  FROM analytics.v_partner_equity_and_distributions WHERE socio NOT LIKE 'Socio de más' ORDER BY socio;
DO $$ DECLARE r record; BEGIN
  DELETE FROM fin.partners WHERE full_name = 'Socio de más';
  SELECT * INTO r FROM analytics.v_partner_equity_and_distributions WHERE socio = 'Ana Socia';
  IF r.aportes_efectivo <> 50000 OR r.capital_aportado_neto <> 50000 OR r.utilidades_asignadas <> 38000 OR r.dividendos_brutos_pagados <> 38000
     OR r.dividendos_netos_pagados <> 36100 OR r.isr_retenido <> 1900 OR r.dividendos_pendientes_por_pagar <> 0
     OR r.saldo_por_cobrar_al_socio <> 2000 OR r.saldo_cuenta_corriente <> -2000 OR r.acciones_o_cuotas <> 450 THEN
    RAISE EXCEPTION 'FALLO: vista de socios (Ana) %', r; END IF;
  SELECT * INTO r FROM analytics.v_partner_equity_and_distributions WHERE socio = 'Beto Socio';
  IF r.aportes_especie <> 12000 OR r.saldo_a_favor_del_socio <> 6000 OR r.saldo_cuenta_corriente <> 6000 OR r.dividendos_netos_pagados <> 21660 THEN
    RAISE EXCEPTION 'FALLO: vista de socios (Beto) %', r; END IF;
  SELECT * INTO r FROM analytics.v_partner_equity_and_distributions WHERE socio = 'Carla Socia';
  IF r.utilidades_reinvertidas <> 3000 OR r.saldo_cuenta_corriente <> 0 OR r.isr_retenido <> 760 THEN
    RAISE EXCEPTION 'FALLO: vista de socios (Carla) %', r; END IF;
  IF NOT (SELECT bool_and(participacion_cuadra) FROM analytics.v_partner_equity_and_distributions) THEN
    RAISE EXCEPTION 'FALLO: la vista indica que las participaciones no cuadran'; END IF;
  RAISE NOTICE 'OK v_partner_equity_and_distributions: capital, participación vigente, dividendos pagados, ISR retenido y cuenta corriente por socio';
END $$;

\echo '--- 25. Estado de resultados completo (diciembre 2026):'
-- Base gerencial: flujo de transacciones (incluye un traslado interno y una transacción sin clasificar)
INSERT INTO fin.money_accounts (id, tenant_id, name, kind) VALUES
 ('a4000000-0000-0000-0000-000000000201','aaaaaaaa-0000-0000-0000-000000000001','Inversión a plazo demo','investment');
INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, amount, amount_gtq, account_id, description, transfer_group_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-06', 20000, 20000,'a4000000-0000-0000-0000-000000000131','Ventas tarjeta dic',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000003','2026-12-06',  5000,  5000,'a4000000-0000-0000-0000-000000000132','Ventas efectivo dic',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-07',  3000,  3000,'a4000000-0000-0000-0000-000000000133','Evento privado',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-07', -6000, -6000,'a4000000-0000-0000-0000-000000000141','Compra de licores',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-07', -2000, -2000,'a4000000-0000-0000-0000-000000000142','Insumos de cocina',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-08', -5000, -5000,'a4000000-0000-0000-0000-000000000151','Sueldos',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-08', -1000, -1000,'a4000000-0000-0000-0000-000000000152','Prestaciones',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-08', -2000, -2000,'a4000000-0000-0000-0000-000000000153','Renta y servicios',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-08',  -500,  -500,'a4000000-0000-0000-0000-000000000154','Gasto no deducible',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',  -300,  -300,'a4000000-0000-0000-0000-000000000155','Comisión bancaria',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',   100,   100,'a4000000-0000-0000-0000-000000000134','Intereses ganados',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',  -800,  -800,'a4000000-0000-0000-0000-000000000156','ISO y patente',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',   -50,   -50,NULL,'Pendiente de clasificar',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',-1500, -1500,'a1000000-0000-0000-0000-000000000014','Compra de mobiliario',NULL);
-- traslado interno entre cuentas propias (no entra al resultado ni al flujo) y traslado a una inversión a plazo (inversión)
INSERT INTO fin.transactions (tenant_id, money_account_id, txn_date, amount, amount_gtq, description, transfer_group_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',-1000,-1000,'Traslado a caja','c4000000-0000-0000-0000-000000000001'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000003','2026-12-09', 1000, 1000,'Traslado a caja','c4000000-0000-0000-0000-000000000001'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-09',-2000,-2000,'Inversión a plazo','c4000000-0000-0000-0000-000000000002'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-000000000201','2026-12-09', 2000, 2000,'Inversión a plazo','c4000000-0000-0000-0000-000000000002');
-- Base contable: pólizas contabilizadas (ingresos 25,000; costos 6,000; gastos; depreciación 1,000)
INSERT INTO acct.journal_entries (id, tenant_id, entry_type, entry_date, description) VALUES
 ('a4000000-0000-0000-0000-0000000000e7','aaaaaaaa-0000-0000-0000-000000000001','ingreso','2026-12-10','Ventas de diciembre'),
 ('a4000000-0000-0000-0000-0000000000e8','aaaaaaaa-0000-0000-0000-000000000001','egreso','2026-12-12','Costos y gastos de diciembre'),
 ('a4000000-0000-0000-0000-0000000000e9','aaaaaaaa-0000-0000-0000-000000000001','depreciacion','2026-12-31','Depreciación de diciembre'),
 ('a4000000-0000-0000-0000-0000000000ea','aaaaaaaa-0000-0000-0000-000000000001','egreso','2026-12-14','Compra de inventario a crédito y venta a crédito');
INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e7',1,'a1000000-0000-0000-0000-000000000011',25000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e7',2,'a4000000-0000-0000-0000-000000000131',0,20000),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e7',3,'a4000000-0000-0000-0000-000000000132',0,5000),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',1,'a4000000-0000-0000-0000-000000000141',6000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',2,'a4000000-0000-0000-0000-000000000151',5000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',3,'a4000000-0000-0000-0000-000000000153',2000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',4,'a4000000-0000-0000-0000-000000000154',500,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',5,'a4000000-0000-0000-0000-000000000156',800,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',6,'a4000000-0000-0000-0000-000000000155',300,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e8',7,'a1000000-0000-0000-0000-000000000017',0,14600),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e9',1,'a1000000-0000-0000-0000-000000000061',1000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000e9',2,'a1000000-0000-0000-0000-000000000015',0,1000),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000ea',1,'a4000000-0000-0000-0000-000000000101',3000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000ea',2,'a4000000-0000-0000-0000-000000000102',2000,0),
 ('aaaaaaaa-0000-0000-0000-000000000001','a4000000-0000-0000-0000-0000000000ea',3,'a1000000-0000-0000-0000-000000000021',0,5000);
SELECT acct.post_entry(id) FROM acct.journal_entries WHERE id IN ('a4000000-0000-0000-0000-0000000000e7','a4000000-0000-0000-0000-0000000000e8',
  'a4000000-0000-0000-0000-0000000000e9','a4000000-0000-0000-0000-0000000000ea') ORDER BY id;
SELECT base, ingresos_totales, costo_ventas, utilidad_bruta, margen_bruto_pct, gastos_operativos, ebitda, margen_ebitda_pct,
       depreciacion_amortizacion, utilidad_operativa_ebit, margen_operativo_pct, ingresos_financieros, gastos_financieros,
       impuestos, utilidad_neta, margen_neto_pct, gastos_deducibles, gastos_no_deducibles, sin_clasificar_neto
  FROM analytics.v_income_statement_full WHERE mes = DATE '2026-12-01' ORDER BY base;
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_income_statement_full WHERE base = 'GERENCIAL' AND mes = DATE '2026-12-01';
  IF r.ingresos_tarjeta <> 20000 OR r.ingresos_efectivo <> 5000 OR r.ingresos_eventos <> 3000 OR r.ingresos_totales <> 28000
     OR r.costo_ventas <> 8000 OR r.utilidad_bruta <> 20000 OR r.margen_bruto_pct <> 71.43
     OR r.gastos_operativos <> 8500 OR r.ebitda <> 11500 OR r.margen_ebitda_pct <> 41.07
     OR r.depreciacion_amortizacion <> 0 OR r.utilidad_operativa_ebit <> 11500 OR r.margen_operativo_pct <> 41.07
     OR r.ingresos_financieros <> 100 OR r.gastos_financieros <> 300 OR r.impuestos <> 800
     OR r.utilidad_neta <> 10500 OR r.margen_neto_pct <> 37.50
     OR r.gastos_deducibles <> 16300 OR r.gastos_no_deducibles <> 500 OR r.sin_clasificar_neto <> -50 THEN
    RAISE EXCEPTION 'FALLO: estado de resultados gerencial %', r; END IF;
  RAISE NOTICE 'OK estado de resultados gerencial: utilidad bruta 71.43 %%, EBITDA 41.07 %%, neta Q10,500 (37.50 %%); traslados y rubros fuera del resultado excluidos';
END $$;
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_income_statement_full WHERE base = 'CONTABLE' AND mes = DATE '2026-12-01';
  IF r.ingresos_totales <> 25000 OR r.costo_ventas <> 6000 OR r.utilidad_bruta <> 19000 OR r.margen_bruto_pct <> 76.00
     OR r.gastos_operativos <> 7500 OR r.ebitda <> 11500 OR r.margen_ebitda_pct <> 46.00
     OR r.depreciacion_amortizacion <> 1000 OR r.utilidad_operativa_ebit <> 10500 OR r.margen_operativo_pct <> 42.00
     OR r.gastos_financieros <> 300 OR r.impuestos <> 800 OR r.utilidad_neta <> 9400 OR r.margen_neto_pct <> 37.60
     OR r.gastos_deducibles <> 14300 OR r.gastos_no_deducibles <> 500 THEN
    RAISE EXCEPTION 'FALLO: estado de resultados contable %', r; END IF;
  RAISE NOTICE 'OK estado de resultados contable (pólizas): bruta 76.00 %%, EBITDA 46.00 %%, EBIT 42.00 %% con depreciación Q1,000, neta Q9,400 (37.60 %%)';
END $$;

\echo '--- 26. Flujo de caja y índices financieros:'
SELECT mes, saldo_inicial, cobros_operativos, pagos_operativos, flujo_operativo, flujo_inversion, aportes_retiros_capital,
       prestamos_socios_neto, pago_utilidades_dividendos, otros_financiamiento, flujo_financiamiento, flujo_neto, saldo_final
  FROM analytics.v_cash_flow_statement ORDER BY mes;
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_cash_flow_statement WHERE mes = DATE '2026-12-01';
  IF r.flujo_inversion <> -3500 OR r.pago_utilidades_dividendos <> -72200 OR r.aportes_retiros_capital <> 0
     OR r.prestamos_socios_neto <> -6448.63 OR r.flujo_financiamiento <> -78648.63
     OR r.flujo_neto <> r.flujo_operativo + r.flujo_inversion + r.flujo_financiamiento
     OR r.saldo_final <> r.saldo_inicial + r.flujo_neto THEN
    RAISE EXCEPTION 'FALLO: flujo de caja diciembre %', r; END IF;
  RAISE NOTICE 'OK flujo de caja dic: inversión -3,500, dividendos -72,200, préstamos de socios -6,448.63; saldo final = inicial + flujo neto';
END $$;
DO $$ DECLARE r record; v_prev numeric; v_bad int := 0; BEGIN
  FOR r IN SELECT * FROM analytics.v_cash_flow_statement ORDER BY mes LOOP
    IF r.saldo_final <> r.saldo_inicial + r.flujo_neto THEN v_bad := v_bad + 1; END IF;
    IF v_prev IS NOT NULL AND r.saldo_inicial <> v_prev THEN v_bad := v_bad + 1; END IF;
    v_prev := r.saldo_final;
  END LOOP;
  IF v_bad > 0 THEN RAISE EXCEPTION 'FALLO: continuidad de saldos del flujo de caja (%)', v_bad; END IF;
  IF (SELECT aportes_retiros_capital FROM analytics.v_cash_flow_statement WHERE mes = DATE '2026-11-01') <> 50000
     OR (SELECT prestamos_socios_neto FROM analytics.v_cash_flow_statement WHERE mes = DATE '2026-11-01') <> 10000 THEN
    RAISE EXCEPTION 'FALLO: financiamiento de noviembre'; END IF;
  RAISE NOTICE 'OK el saldo final de cada mes es el inicial del siguiente; nov: aporte +50,000 y préstamo de socio +10,000 en financiamiento';
END $$;
-- La reposición de caja chica (traslado entre cuentas propias) no aparece como flujo
DO $$ BEGIN
  IF (SELECT sum(amount_gtq) FROM fin.transactions WHERE reference = 'REP-1') <> 0 THEN RAISE EXCEPTION 'FALLO: traslado de reposición'; END IF;
  RAISE NOTICE 'OK los traslados entre cuentas propias (reposición de caja chica) se excluyen del flujo';
END $$;

SELECT mes, base_resultados, margen_bruto_pct, ebitda_pct, margen_operativo_pct, margen_neto_pct, costo_primo_pct, pct_licor_sobre_ingresos, licor_base,
       pct_mano_de_obra_sobre_ingresos, liquidez_corriente, prueba_acida, endeudamiento, dias_inventario, dias_cxc, dias_cxp
  FROM analytics.v_financial_ratios ORDER BY mes;
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_financial_ratios WHERE mes = DATE '2026-12-01';
  IF r.base_resultados <> 'CONTABLE' OR r.margen_bruto_pct <> 76.00 OR r.ebitda_pct <> 46.00 OR r.margen_operativo_pct <> 42.00
     OR r.margen_neto_pct <> 37.60 OR r.costo_primo_pct <> 44.00 OR r.pct_licor_sobre_ingresos <> 24.00 OR r.licor_base <> 'COMPRAS'
     OR r.pct_mano_de_obra_sobre_ingresos <> 20.00 THEN
    RAISE EXCEPTION 'FALLO: índices de resultados %', r; END IF;
  RAISE NOTICE 'OK índices dic: margen bruto 76 %%, operativo 42 %%, neto 37.6 %%, costo primo 44 %%, licor 24 %%, mano de obra 20 %%';
END $$;
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_financial_ratios WHERE mes = DATE '2026-11-01';
  IF r.licor_base <> 'CONSUMO' THEN RAISE EXCEPTION 'FALLO: licor de noviembre debe usar el consumo del inventario'; END IF;
  RAISE NOTICE 'OK el %% de licor usa el consumo del inventario al costo cuando existe (nov)';
END $$;

-- Razones de balance (diciembre, base contable): cifras verificadas a mano contra las pólizas de prueba
DO $$ DECLARE r record; BEGIN
  SELECT * INTO r FROM analytics.v_financial_ratios WHERE mes = DATE '2026-12-01';
  IF r.activo_corriente <> 16755 OR r.pasivo_corriente <> 82921.29 OR r.activo_total <> 27555 OR r.pasivo_total <> 82921.29
     OR r.inventarios <> 3000 OR r.cuentas_por_cobrar <> 2000 OR r.cuentas_por_pagar <> 5560 THEN
    RAISE EXCEPTION 'FALLO: componentes de balance de las razones: %', r; END IF;
  IF r.liquidez_corriente <> 0.20 OR r.prueba_acida <> 0.17 OR round(r.endeudamiento, 4) <> 3.0093 THEN
    RAISE EXCEPTION 'FALLO: liquidez / prueba ácida / endeudamiento: %', r; END IF;
  IF r.dias_inventario <> 15.5 OR r.dias_cxc <> 2.5 OR r.dias_cxp <> 28.7 THEN
    RAISE EXCEPTION 'FALLO: días de inventario / CxC / CxP: %', r; END IF;
  RAISE NOTICE 'OK razones de liquidez (0.20 / 0.17), endeudamiento (3.01) y días de inventario 15.5, CxC 2.5, CxP 28.7';
END $$;

-- Acceso por módulo (v2.2): sin fin/acct no se ve sociedad, socios ni las vistas financieras nuevas
SELECT set_config('app.modules','inv',false) \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM fin.partners) + (SELECT count(*) FROM fin.partner_capital_movements) + (SELECT count(*) FROM fin.partner_loans)
     + (SELECT count(*) FROM fin.partner_loan_movements) + (SELECT count(*) FROM fin.distribution_runs) + (SELECT count(*) FROM fin.distribution_lines)
     + (SELECT count(*) FROM fin.profit_distributions) + (SELECT count(*) FROM analytics.v_partner_equity_and_distributions)
     + (SELECT count(*) FROM analytics.v_income_statement_full) + (SELECT count(*) FROM analytics.v_cash_flow_statement)
     + (SELECT count(*) FROM analytics.v_financial_ratios) <> 0 THEN
    RAISE EXCEPTION 'FALLO: módulo inv ve sociedad, socios o vistas financieras'; END IF;
  RAISE NOTICE 'OK sociedad, socios y vistas financieras invisibles sin los módulos fin/acct';
END $$;
SELECT set_config('app.modules','fin',false) \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM fin.partners) = 0 OR (SELECT count(*) FROM analytics.v_partner_equity_and_distributions) = 0
     OR (SELECT count(*) FROM analytics.v_cash_flow_statement) = 0 THEN RAISE EXCEPTION 'FALLO: módulo fin no ve socios o flujo'; END IF;
  IF (SELECT count(*) FROM analytics.v_income_statement_full WHERE base = 'CONTABLE') <> 0 THEN
    RAISE EXCEPTION 'FALLO: módulo fin ve la base contable (requiere acct)'; END IF;
  RAISE NOTICE 'OK con solo el módulo fin se ven socios y flujo, pero no la base contable del estado de resultados';
END $$;
SELECT set_config('app.modules','*',false) \gset

-- =============================================================================
-- v2.3 Gestión de personas (hr)
-- =============================================================================
\echo '--- 27. Estructura organizacional y descriptores de puesto:'
INSERT INTO hr.departments (id, tenant_id, code, name, parent_department_id, branch_id, cost_center_code) VALUES
 ('a5000000-0000-0000-0000-000000000d01','aaaaaaaa-0000-0000-0000-000000000001','OPS','Operaciones',NULL,'a0000000-0000-0000-0000-0000000000b1','CC-OPS'),
 ('a5000000-0000-0000-0000-000000000d02','aaaaaaaa-0000-0000-0000-000000000001','BAR','Barra','a5000000-0000-0000-0000-000000000d01','a0000000-0000-0000-0000-0000000000b1','CC-BAR'),
 ('a5000000-0000-0000-0000-000000000d03','aaaaaaaa-0000-0000-0000-000000000001','COC','Cocina','a5000000-0000-0000-0000-000000000d01','a0000000-0000-0000-0000-0000000000b1','CC-COC'),
 ('a5000000-0000-0000-0000-000000000d04','aaaaaaaa-0000-0000-0000-000000000001','ADM','Administración',NULL,NULL,'CC-ADM');
DO $$ BEGIN
  UPDATE hr.departments SET parent_department_id = 'a5000000-0000-0000-0000-000000000d02' WHERE code = 'OPS';
  RAISE EXCEPTION 'FALLO: jerarquía circular de departamentos';
EXCEPTION WHEN SQLSTATE 'HR001' THEN RAISE NOTICE 'OK la jerarquía de departamentos no puede ser circular';
END $$;
INSERT INTO hr.job_positions (id, tenant_id, code, title, department_id, reports_to_position_id, hierarchy_level, salary_band_min, salary_band_max, headcount_planned) VALUES
 ('a5000000-0000-0000-0000-000000000e01','aaaaaaaa-0000-0000-0000-000000000001','GER','Gerente de operaciones','a5000000-0000-0000-0000-000000000d01',NULL,2,8000,12000,1),
 ('a5000000-0000-0000-0000-000000000e02','aaaaaaaa-0000-0000-0000-000000000001','JBAR','Jefe de barra','a5000000-0000-0000-0000-000000000d02','a5000000-0000-0000-0000-000000000e01',3,5000,7000,1),
 ('a5000000-0000-0000-0000-000000000e03','aaaaaaaa-0000-0000-0000-000000000001','BART','Bartender','a5000000-0000-0000-0000-000000000d02','a5000000-0000-0000-0000-000000000e02',4,3500,4500,3),
 ('a5000000-0000-0000-0000-000000000e04','aaaaaaaa-0000-0000-0000-000000000001','COCI','Cocinero','a5000000-0000-0000-0000-000000000d03','a5000000-0000-0000-0000-000000000e01',4,3800,5000,2);
DO $$ BEGIN
  UPDATE hr.job_positions SET reports_to_position_id = 'a5000000-0000-0000-0000-000000000e03' WHERE code = 'GER';
  RAISE EXCEPTION 'FALLO: organigrama circular';
EXCEPTION WHEN SQLSTATE 'HR001' THEN RAISE NOTICE 'OK el organigrama de puestos no puede ser circular';
END $$;
DO $$ BEGIN
  INSERT INTO hr.job_positions (tenant_id, code, title, department_id, salary_band_min, salary_band_max)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','X','Banda mala','a5000000-0000-0000-0000-000000000d02',5000,4000);
  RAISE EXCEPTION 'FALLO: banda salarial invertida';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK la banda salarial exige mínimo <= máximo';
END $$;
-- Descriptores versionados
INSERT INTO hr.job_descriptions (id, tenant_id, position_id, objective, education, experience, kpis) VALUES
 ('a5000000-0000-0000-0000-000000005001','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000e03',
  'Preparar y servir bebidas con el estándar de la casa','Diversificado','1 año en barra','["Merma de licor < 3 %"]');
DO $$ BEGIN
  UPDATE hr.job_descriptions SET status = 'active', valid_from = '2026-01-01' WHERE id = 'a5000000-0000-0000-0000-000000005001';
  RAISE EXCEPTION 'FALLO: descriptor activo sin responsabilidades';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un descriptor vigente exige responsabilidades y fecha de vigencia';
END $$;
UPDATE hr.job_descriptions SET status = 'active', valid_from = '2026-01-01',
       responsibilities = '["Preparar cócteles","Controlar inventario de barra","Cerrar caja de barra"]',
       competencies = '["Servicio al cliente","Trabajo bajo presión"]'
 WHERE id = 'a5000000-0000-0000-0000-000000005001';
DO $$ BEGIN
  UPDATE hr.job_descriptions SET objective = 'otro' WHERE id = 'a5000000-0000-0000-0000-000000005001';
  RAISE EXCEPTION 'FALLO: descriptor vigente editable';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK un descriptor vigente no se edita (se versiona)';
END $$;
DO $$ BEGIN
  INSERT INTO hr.job_descriptions (tenant_id, position_id, objective, status) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000e03','x','active');
  RAISE EXCEPTION 'FALLO: descriptor nace activo';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK un descriptor nace en borrador';
END $$;
INSERT INTO hr.job_descriptions (id, tenant_id, position_id, objective, responsibilities) VALUES
 ('a5000000-0000-0000-0000-000000005002','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000e03',
  'Preparar y servir bebidas; apoyar inventario semanal','["Preparar cócteles","Conteo semanal de barra","Cerrar caja de barra"]');
UPDATE hr.job_descriptions SET status = 'active', valid_from = '2026-07-01' WHERE id = 'a5000000-0000-0000-0000-000000005002';
DO $$ DECLARE v1 hr.job_descriptions%ROWTYPE; v2 hr.job_descriptions%ROWTYPE; BEGIN
  SELECT * INTO v1 FROM hr.job_descriptions WHERE id = 'a5000000-0000-0000-0000-000000005001';
  SELECT * INTO v2 FROM hr.job_descriptions WHERE id = 'a5000000-0000-0000-0000-000000005002';
  IF v1.version <> 1 OR v2.version <> 2 OR v1.status <> 'archived' OR v1.valid_to <> DATE '2026-06-30' OR v2.status <> 'active' THEN
    RAISE EXCEPTION 'FALLO: versionado de descriptores % %', v1, v2; END IF;
  RAISE NOTICE 'OK descriptor del puesto versionado: v2 vigente desde 01-jul y v1 archivada al 30-jun';
END $$;

\echo '--- 28. Expediente, altas, bajas y movimientos:'
INSERT INTO hr.employees (id, tenant_id, full_name, alias, hire_date, position_id, manager_employee_id, document_number, nit, igss_affiliation,
       irtra_affiliation, birth_date, gender, address_line, address_municipality, address_department, emergency_contact_name, emergency_contact_phone,
       emergency_contact_relationship, payroll_bank_name, payroll_bank_account_type, payroll_bank_account_number, contract_type, work_shift_type, weekly_hours) VALUES
 ('a5000000-0000-0000-0000-000000000f01','aaaaaaaa-0000-0000-0000-000000000001','Gabriela Demo','Gaby','2024-03-01','a5000000-0000-0000-0000-000000000e01',NULL,
  '1234567890101','1234567K','IGSS-001','IRTRA-001','1990-05-10','F','Zona 10','Guatemala','Guatemala','Pedro Demo','55550000','Hermano',
  'Banco','monetaria','900123456789','indefinido','diurna',44);
INSERT INTO hr.employees (id, tenant_id, full_name, hire_date, position_id, manager_employee_id, contract_type) VALUES
 ('a5000000-0000-0000-0000-000000000f02','aaaaaaaa-0000-0000-0000-000000000001','Hugo Demo','2025-01-15','a5000000-0000-0000-0000-000000000e02','a5000000-0000-0000-0000-000000000f01','indefinido'),
 ('a5000000-0000-0000-0000-000000000f03','aaaaaaaa-0000-0000-0000-000000000001','Ivan Demo','2025-06-01','a5000000-0000-0000-0000-000000000e03','a5000000-0000-0000-0000-000000000f02','por_turnos'),
 ('a5000000-0000-0000-0000-000000000f04','aaaaaaaa-0000-0000-0000-000000000001','Julia Demo','2026-02-01','a5000000-0000-0000-0000-000000000e03','a5000000-0000-0000-0000-000000000f02','indefinido'),
 ('a5000000-0000-0000-0000-000000000f05','aaaaaaaa-0000-0000-0000-000000000001','Karla Demo','2025-09-01','a5000000-0000-0000-0000-000000000e04','a5000000-0000-0000-0000-000000000f01','indefinido');
INSERT INTO hr.employees (id, tenant_id, full_name) VALUES
 ('a5000000-0000-0000-0000-000000000f06','aaaaaaaa-0000-0000-0000-000000000001','Luis Demo');
DO $$ DECLARE e hr.employees%ROWTYPE; BEGIN
  SELECT * INTO e FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f01';
  IF e.national_id_last4 <> '0101' OR e.bank_account_masked <> '****6789' OR e.department_id <> 'a5000000-0000-0000-0000-000000000d01'
     OR NOT e.is_active OR e.employee_status <> 'active' THEN
    RAISE EXCEPTION 'FALLO: expediente %', e; END IF;
  IF (SELECT department_id FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f03') <> 'a5000000-0000-0000-0000-000000000d02' THEN
    RAISE EXCEPTION 'FALLO: departamento desde el puesto'; END IF;
  RAISE NOTICE 'OK expediente: DPI y cuenta enmascarados automáticamente; el departamento se toma del puesto';
END $$;
DO $$ BEGIN
  UPDATE hr.employees SET document_number = '123456789012' WHERE id = 'a5000000-0000-0000-0000-000000000f02';
  RAISE EXCEPTION 'FALLO: DPI de 12 dígitos';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK el DPI exige 13 dígitos';
END $$;
DO $$ BEGIN
  UPDATE hr.employees SET manager_employee_id = id WHERE id = 'a5000000-0000-0000-0000-000000000f02';
  RAISE EXCEPTION 'FALLO: jefe de sí mismo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK nadie es su propio jefe inmediato';
END $$;
-- Definición de pago (vigencias)
INSERT INTO hr.employee_compensation (tenant_id, employee_id, valid_from, base_salary, incentive_bonus, pay_frequency) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f01','2024-03-01',10000,250,'mensual'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f02','2025-01-15',6000,250,'mensual'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03','2025-06-01',4000,250,'quincenal'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04','2026-02-01',3600,250,'mensual'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f05','2025-09-01',4200,250,'mensual');
DO $$ BEGIN
  INSERT INTO hr.employee_compensation (tenant_id, employee_id, valid_from, base_salary) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04','2026-11-01',5000);
  RAISE EXCEPTION 'FALLO: salario fuera de banda';
EXCEPTION WHEN SQLSTATE 'HR004' THEN RAISE NOTICE 'OK salario fuera de la banda del puesto rechazado';
END $$;
DO $$ BEGIN
  INSERT INTO hr.employee_compensation (tenant_id, employee_id, valid_from, valid_to, base_salary) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03','2025-01-01','2025-12-31',4000);
  RAISE EXCEPTION 'FALLO: vigencias traslapadas';
EXCEPTION WHEN SQLSTATE 'HR007' THEN RAISE NOTICE 'OK las vigencias de pago no se traslapan';
END $$;
DO $$ BEGIN
  UPDATE hr.employee_compensation SET base_salary = 4100 WHERE employee_id = 'a5000000-0000-0000-0000-000000000f03';
  RAISE EXCEPTION 'FALLO: compensación editable';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK la compensación es histórica: no se edita, se crea una nueva vigencia';
END $$;
DO $$ BEGIN
  IF (SELECT base_salary FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f03') <> 4000
     OR (SELECT pay_frequency FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f03') <> 'quincenal' THEN
    RAISE EXCEPTION 'FALLO: expediente no refleja la compensación vigente'; END IF;
  RAISE NOTICE 'OK el expediente refleja la compensación vigente (salario y frecuencia)';
END $$;
-- Alta de Luis con aprobación humana
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status) VALUES
 ('a5000000-0000-0000-0000-000000000c01','aaaaaaaa-0000-0000-0000-000000000001','hr_employee_movement','Alta de Luis como bartender','pending');
INSERT INTO hr.employee_movements (id, tenant_id, employee_id, movement_type, effective_date, new_position_id, new_manager_employee_id,
       new_base_salary, new_pay_frequency, new_contract_type, new_contract_end_date, approval_request_id) VALUES
 ('a5000000-0000-0000-0000-000000004001','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f06','alta','2026-12-01',
  'a5000000-0000-0000-0000-000000000e03','a5000000-0000-0000-0000-000000000f02',3600,'mensual','plazo_fijo','2027-02-28','a5000000-0000-0000-0000-000000000c01');
DO $$ BEGIN
  UPDATE hr.employee_movements SET status = 'approved' WHERE id = 'a5000000-0000-0000-0000-000000004001';
  RAISE EXCEPTION 'FALLO: movimiento aprobado con solicitud pendiente';
EXCEPTION WHEN SQLSTATE 'HR002' THEN RAISE NOTICE 'OK un movimiento de personal exige aprobación humana aprobada';
END $$;
UPDATE platform.approval_requests SET status = 'approved', responded_at = now() WHERE id = 'a5000000-0000-0000-0000-000000000c01';
UPDATE hr.employee_movements SET status = 'approved' WHERE id = 'a5000000-0000-0000-0000-000000004001';
UPDATE hr.employee_movements SET status = 'applied' WHERE id = 'a5000000-0000-0000-0000-000000004001';
DO $$ DECLARE e hr.employees%ROWTYPE; m hr.employee_movements%ROWTYPE; BEGIN
  SELECT * INTO e FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f06';
  SELECT * INTO m FROM hr.employee_movements WHERE id = 'a5000000-0000-0000-0000-000000004001';
  IF e.hire_date <> DATE '2026-12-01' OR e.position_id <> 'a5000000-0000-0000-0000-000000000e03' OR e.department_id <> 'a5000000-0000-0000-0000-000000000d02'
     OR e.role_title <> 'Bartender' OR e.contract_type <> 'plazo_fijo' OR e.contract_end_date <> DATE '2027-02-28'
     OR e.manager_employee_id <> 'a5000000-0000-0000-0000-000000000f02' OR m.compensation_id IS NULL
     OR (SELECT base_salary FROM hr.employee_compensation WHERE id = m.compensation_id) <> 3600 OR m.applied_at IS NULL THEN
    RAISE EXCEPTION 'FALLO: alta % %', e, m; END IF;
  RAISE NOTICE 'OK alta aplicada: fecha de ingreso, puesto, departamento, jefe, contrato a plazo fijo y vigencia de pago';
END $$;
-- Ajuste salarial de Ivan y cambio de puesto de Julia
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a5000000-0000-0000-0000-000000000c02','aaaaaaaa-0000-0000-0000-000000000001','hr_employee_movement','Movimientos de diciembre','approved', now());
INSERT INTO hr.employee_movements (id, tenant_id, employee_id, movement_type, effective_date, new_base_salary, new_pay_frequency, reason, approval_request_id, status) VALUES
 ('a5000000-0000-0000-0000-000000004002','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03','ajuste_salarial','2026-12-01',4400,'mensual','Evaluación 2026','a5000000-0000-0000-0000-000000000c02','approved'),
 ('a5000000-0000-0000-0000-000000004003','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03','ajuste_salarial','2026-12-15',6000,NULL,'Prueba fuera de banda','a5000000-0000-0000-0000-000000000c02','approved');
DO $$ BEGIN
  INSERT INTO hr.employee_movements (tenant_id, employee_id, movement_type, effective_date, reason, approval_request_id, status) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04','cambio_puesto','2026-11-15','Sin puesto','a5000000-0000-0000-0000-000000000c02','approved');
  RAISE EXCEPTION 'FALLO: cambio de puesto sin puesto nuevo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un cambio de puesto exige el puesto nuevo';
END $$;
INSERT INTO hr.employee_movements (id, tenant_id, employee_id, movement_type, effective_date, new_base_salary, new_position_id, reason, approval_request_id, status) VALUES
 ('a5000000-0000-0000-0000-000000004004','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04','cambio_puesto','2026-11-15',3900,'a5000000-0000-0000-0000-000000000e03','Pasa a cocina','a5000000-0000-0000-0000-000000000c02','approved');
DO $$ BEGIN
  UPDATE hr.employee_movements SET new_position_id = 'a5000000-0000-0000-0000-000000000e04' WHERE id = 'a5000000-0000-0000-0000-000000004004';
  RAISE EXCEPTION 'FALLO: movimiento aprobado editable';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK un movimiento aprobado no cambia de datos';
END $$;
UPDATE hr.employee_movements SET status = 'cancelled', cancel_reason = 'Puesto equivocado' WHERE id = 'a5000000-0000-0000-0000-000000004004';
INSERT INTO hr.employee_movements (id, tenant_id, employee_id, movement_type, effective_date, new_position_id, new_manager_employee_id, new_base_salary, reason, approval_request_id, status) VALUES
 ('a5000000-0000-0000-0000-000000004005','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04','cambio_puesto','2026-11-15',
  'a5000000-0000-0000-0000-000000000e04','a5000000-0000-0000-0000-000000000f01',3900,'Pasa a cocina','a5000000-0000-0000-0000-000000000c02','approved');
UPDATE hr.employee_movements SET status = 'applied' WHERE id IN ('a5000000-0000-0000-0000-000000004002','a5000000-0000-0000-0000-000000004005');
DO $$ BEGIN
  UPDATE hr.employee_movements SET status = 'applied' WHERE id = 'a5000000-0000-0000-0000-000000004003';
  RAISE EXCEPTION 'FALLO: ajuste fuera de banda aplicado';
EXCEPTION WHEN SQLSTATE 'HR004' THEN RAISE NOTICE 'OK un ajuste salarial fuera de la banda del puesto no se aplica';
END $$;
UPDATE hr.employee_movements SET status = 'cancelled', cancel_reason = 'Fuera de banda' WHERE id = 'a5000000-0000-0000-0000-000000004003';
DO $$ DECLARE m hr.employee_movements%ROWTYPE; BEGIN
  SELECT * INTO m FROM hr.employee_movements WHERE id = 'a5000000-0000-0000-0000-000000004005';
  IF m.prev_position_id <> 'a5000000-0000-0000-0000-000000000e03' OR m.prev_department_id <> 'a5000000-0000-0000-0000-000000000d02'
     OR m.prev_base_salary <> 3600 OR m.prev_manager_employee_id <> 'a5000000-0000-0000-0000-000000000f02' THEN
    RAISE EXCEPTION 'FALLO: foto anterior del movimiento %', m; END IF;
  IF (SELECT department_id FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f04') <> 'a5000000-0000-0000-0000-000000000d03'
     OR (SELECT valid_to FROM hr.employee_compensation WHERE employee_id = 'a5000000-0000-0000-0000-000000000f04' AND valid_from = '2026-02-01') <> DATE '2026-11-14'
     OR (SELECT valid_to FROM hr.employee_compensation WHERE employee_id = 'a5000000-0000-0000-0000-000000000f03' AND valid_from = '2025-06-01') <> DATE '2026-11-30'
     OR (SELECT base_salary FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f03') <> 4400 THEN
    RAISE EXCEPTION 'FALLO: efectos del cambio de puesto / ajuste salarial'; END IF;
  RAISE NOTICE 'OK cambio de puesto y ajuste salarial: foto anterior guardada, vigencias cerradas y abiertas, expediente al día';
END $$;
DO $$ BEGIN
  UPDATE hr.employee_movements SET reason = 'otro' WHERE id = 'a5000000-0000-0000-0000-000000004002';
  RAISE EXCEPTION 'FALLO: movimiento aplicado editable';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK un movimiento aplicado es inmutable (historial)';
END $$;
DO $$ BEGIN
  DELETE FROM hr.employee_movements WHERE id = 'a5000000-0000-0000-0000-000000004002';
  RAISE EXCEPTION 'FALLO: movimiento aplicado borrado';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK un movimiento aplicado no se borra';
END $$;
-- Baja por renuncia de Karla
DO $$ BEGIN
  INSERT INTO hr.employee_movements (tenant_id, employee_id, movement_type, effective_date, approval_request_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f05','baja_renuncia','2026-11-30','a5000000-0000-0000-0000-000000000c02');
  RAISE EXCEPTION 'FALLO: baja sin motivo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK una baja exige motivo';
END $$;
INSERT INTO hr.employee_movements (id, tenant_id, employee_id, movement_type, effective_date, reason, is_rehire_eligible, approval_request_id, status) VALUES
 ('a5000000-0000-0000-0000-000000004006','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f05','baja_renuncia','2026-11-30',
  'Renuncia voluntaria','true','a5000000-0000-0000-0000-000000000c02','approved');
DO $$ BEGIN
  UPDATE hr.employee_movements SET status = 'applied' WHERE id = 'a5000000-0000-0000-0000-000000004006';
  RAISE EXCEPTION 'FALLO: baja sin carta';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK una baja aplicada exige la carta o el acta de respaldo';
END $$;
INSERT INTO core.attachments (id, tenant_id, kind, storage_uri) VALUES
 ('a5000000-0000-0000-0000-000000000a01','aaaaaaaa-0000-0000-0000-000000000001','termination_letter','s3://demo/renuncia-karla.pdf'),
 ('a5000000-0000-0000-0000-000000000a02','aaaaaaaa-0000-0000-0000-000000000001','igss_certificate','s3://demo/igss-julia.pdf'),
 ('a5000000-0000-0000-0000-000000000a03','aaaaaaaa-0000-0000-0000-000000000001','disciplinary_act','s3://demo/acta-julia.pdf');
UPDATE hr.employee_movements SET status = 'applied', attachment_id = 'a5000000-0000-0000-0000-000000000a01' WHERE id = 'a5000000-0000-0000-0000-000000004006';
DO $$ DECLARE e hr.employees%ROWTYPE; BEGIN
  SELECT * INTO e FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f05';
  IF e.employee_status <> 'terminated' OR e.is_active OR e.termination_date <> DATE '2026-11-30'
     OR (SELECT valid_to FROM hr.employee_compensation WHERE employee_id = e.id) <> DATE '2026-11-30' THEN
    RAISE EXCEPTION 'FALLO: baja %', e; END IF;
  RAISE NOTICE 'OK baja por renuncia: colaborador inactivo, fecha de baja y pago cerrado al 30-nov';
END $$;
DO $$ BEGIN
  INSERT INTO hr.employee_movements (id, tenant_id, employee_id, movement_type, effective_date, new_base_salary, approval_request_id, status) VALUES
   ('a5000000-0000-0000-0000-000000004007','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f05','ajuste_salarial','2026-12-01',4300,'a5000000-0000-0000-0000-000000000c02','approved');
  UPDATE hr.employee_movements SET status = 'applied' WHERE id = 'a5000000-0000-0000-0000-000000004007';
  RAISE EXCEPTION 'FALLO: movimiento sobre un colaborador dado de baja';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK no se aplican movimientos a un colaborador dado de baja (salvo reingreso)';
END $$;

\echo '--- 29. Turnos, asistencia, vacaciones, permisos y suspensiones:'
INSERT INTO hr.shift_templates (id, tenant_id, code, name, shift_kind, start_time, end_time, break_minutes, late_tolerance_minutes, department_id) VALUES
 ('a5000000-0000-0000-0000-000000003001','aaaaaaaa-0000-0000-0000-000000000001','BAR-CIERRE','Barra cierre','cierre','18:00','02:00',30,10,'a5000000-0000-0000-0000-000000000d02'),
 ('a5000000-0000-0000-0000-000000003002','aaaaaaaa-0000-0000-0000-000000000001','APERTURA','Apertura','apertura','10:00','18:00',60,5,NULL);
SELECT count(hr.schedule_shift('a5000000-0000-0000-0000-000000000f03','a5000000-0000-0000-0000-000000003001', d::date)) AS turnos_programados FROM generate_series(DATE '2026-12-02', DATE '2026-12-04', interval '1 day') d \gset
DO $$ DECLARE s hr.shift_schedules%ROWTYPE; BEGIN
  IF (SELECT expected_hours FROM hr.shift_templates WHERE code = 'BAR-CIERRE') <> 7.5
     OR (SELECT expected_hours FROM hr.shift_templates WHERE code = 'APERTURA') <> 7 THEN RAISE EXCEPTION 'FALLO: horas esperadas'; END IF;
  SELECT * INTO s FROM hr.shift_schedules WHERE employee_id = 'a5000000-0000-0000-0000-000000000f03' AND work_date = '2026-12-02';
  IF s.planned_start <> TIMESTAMPTZ '2026-12-02 18:00-06' OR s.planned_end <> TIMESTAMPTZ '2026-12-03 02:00-06'
     OR s.department_id <> 'a5000000-0000-0000-0000-000000000d02' OR s.break_minutes <> 30 THEN
    RAISE EXCEPTION 'FALLO: turno desde plantilla %', s; END IF;
  RAISE NOTICE 'OK plantillas de turno: horas esperadas (cierre 7.5 h cruzando medianoche) y turno programado en hora de Guatemala';
END $$;
INSERT INTO hr.attendance_punches (tenant_id, employee_id, punch_at, punch_type, work_date, diff_minutes) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03','2026-12-02 18:05-06','entrada','2026-12-02',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03','2026-12-03 18:25-06','entrada','2026-12-03',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04','2026-12-02 10:12-06','entrada','2026-12-02',-12);
-- Catálogos de referencia (conceptos antes que tipos de ausencia, que apuntan a los descuentos)
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class) VALUES
 ('a5000000-0000-0000-0000-000000000b01','aaaaaaaa-0000-0000-0000-000000000001','6.1.10','Sueldos y salarios','expense'),
 ('a5000000-0000-0000-0000-000000000b02','aaaaaaaa-0000-0000-0000-000000000001','6.1.11','Bonificación incentivo','expense'),
 ('a5000000-0000-0000-0000-000000000b03','aaaaaaaa-0000-0000-0000-000000000001','6.1.12','Cuotas patronales','expense'),
 ('a5000000-0000-0000-0000-000000000b04','aaaaaaaa-0000-0000-0000-000000000001','6.1.13','Prestaciones laborales','expense'),
 ('a5000000-0000-0000-0000-000000000b05','aaaaaaaa-0000-0000-0000-000000000001','2.1.20','Sueldos por pagar','liability'),
 ('a5000000-0000-0000-0000-000000000b06','aaaaaaaa-0000-0000-0000-000000000001','2.1.21','IGSS por pagar','liability'),
 ('a5000000-0000-0000-0000-000000000b07','aaaaaaaa-0000-0000-0000-000000000001','2.1.22','IRTRA e INTECAP por pagar','liability'),
 ('a5000000-0000-0000-0000-000000000b08','aaaaaaaa-0000-0000-0000-000000000001','2.1.23','Provisiones laborales por pagar','liability'),
 ('a5000000-0000-0000-0000-000000000b09','aaaaaaaa-0000-0000-0000-000000000001','2.1.24','ISR asalariados por pagar','liability');
SELECT hr.seed_guatemala_pay_concepts(jsonb_build_object(
  'SALARIO',            jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b01','credit','a5000000-0000-0000-0000-000000000b05'),
  'BONIF_INCENTIVO',    jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b02','credit','a5000000-0000-0000-0000-000000000b05'),
  'IGSS_LABORAL',       jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b05','credit','a5000000-0000-0000-0000-000000000b06'),
  'ISR_EMPLEADO',       jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b05','credit','a5000000-0000-0000-0000-000000000b09'),
  'DESC_AUSENCIA',      jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b05','credit','a5000000-0000-0000-0000-000000000b01'),
  'DESC_SUSPENSION',    jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b05','credit','a5000000-0000-0000-0000-000000000b01'),
  'IGSS_PATRONAL',      jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b03','credit','a5000000-0000-0000-0000-000000000b06'),
  'IRTRA',              jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b03','credit','a5000000-0000-0000-0000-000000000b07'),
  'INTECAP',            jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b03','credit','a5000000-0000-0000-0000-000000000b07'),
  'PROV_AGUINALDO',     jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b04','credit','a5000000-0000-0000-0000-000000000b08'),
  'PROV_BONO14',        jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b04','credit','a5000000-0000-0000-0000-000000000b08'),
  'PROV_VACACIONES',    jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b04','credit','a5000000-0000-0000-0000-000000000b08'),
  'PROV_INDEMNIZACION', jsonb_build_object('debit','a5000000-0000-0000-0000-000000000b04','credit','a5000000-0000-0000-0000-000000000b08')
)) AS conceptos_creados \gset
SELECT hr.seed_guatemala_leave_types() AS tipos_ausencia \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM hr.pay_concepts) <> 21 OR (SELECT count(*) FROM hr.leave_types) <> 9 THEN RAISE EXCEPTION 'FALLO: catálogos'; END IF;
  IF (SELECT count(*) FROM hr.pay_concepts WHERE debit_account_id IS NOT NULL AND credit_account_id IS NOT NULL) <> 13
     OR (SELECT default_rate_pct FROM hr.pay_concepts WHERE code = 'IGSS_LABORAL') <> 4.83
     OR (SELECT default_rate_pct FROM hr.pay_concepts WHERE code = 'IGSS_PATRONAL') <> 10.67
     OR (SELECT is_provision_base FROM hr.pay_concepts WHERE code = 'BONIF_INCENTIVO')
     OR (SELECT pay_concept_id FROM hr.leave_types WHERE code = 'SUSP') <> (SELECT id FROM hr.pay_concepts WHERE code = 'DESC_SUSPENSION') THEN
    RAISE EXCEPTION 'FALLO: conceptos de pago o tipos de ausencia'; END IF;
  RAISE NOTICE 'OK 21 conceptos de pago Guatemala (13 con cuentas contables) y 9 tipos de ausencia con su descuento en planilla';
END $$;
DO $$ BEGIN
  INSERT INTO hr.pay_concepts (tenant_id, code, name, concept_kind, is_igss_subject) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','MAL','Descuento afecto a IGSS','deduction',true);
  RAISE EXCEPTION 'FALLO: descuento marcado como afecto';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK solo los devengados pueden ser afectos a IGSS/ISR o base de prestaciones';
END $$;
-- Vacaciones de Ivan (15 días hábiles por año de servicio)
INSERT INTO hr.leave_requests (id, tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id) VALUES
 ('a5000000-0000-0000-0000-000000003101','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03',
  (SELECT id FROM hr.leave_types WHERE code = 'VAC'),'2026-12-07','2026-12-12','approved','a5000000-0000-0000-0000-000000000f02');
DO $$ DECLARE r hr.leave_requests%ROWTYPE; b hr.vacation_balances%ROWTYPE; BEGIN
  SELECT * INTO r FROM hr.leave_requests WHERE id = 'a5000000-0000-0000-0000-000000003101';
  SELECT * INTO b FROM hr.vacation_balances WHERE id = r.vacation_balance_id;
  IF r.days_count <> 6 OR b.service_year <> 1 OR b.days_entitled <> 15 OR b.days_taken <> 6 OR b.days_available <> 9
     OR (SELECT count(*) FROM hr.vacation_balances WHERE employee_id = r.employee_id) <> 2 THEN
    RAISE EXCEPTION 'FALLO: saldo de vacaciones % %', r, b; END IF;
  RAISE NOTICE 'OK vacaciones: 6 días hábiles (lun-sáb) descontados del año de servicio más antiguo (15 - 6 = 9)';
END $$;
DO $$ BEGIN
  INSERT INTO hr.leave_requests (tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03',(SELECT id FROM hr.leave_types WHERE code = 'VAC'),
    '2026-12-14','2027-01-08','approved','a5000000-0000-0000-0000-000000000f02');
  RAISE EXCEPTION 'FALLO: vacaciones sin saldo';
EXCEPTION WHEN SQLSTATE 'HR008' THEN RAISE NOTICE 'OK no se aprueban vacaciones sin saldo suficiente';
END $$;
DO $$ BEGIN
  INSERT INTO hr.leave_requests (tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03',(SELECT id FROM hr.leave_types WHERE code = 'PCG'),
    '2026-12-10','2026-12-10','approved','a5000000-0000-0000-0000-000000000f02');
  RAISE EXCEPTION 'FALLO: ausencias traslapadas';
EXCEPTION WHEN SQLSTATE 'HR007' THEN RAISE NOTICE 'OK dos ausencias del mismo colaborador no se traslapan';
END $$;
DO $$ BEGIN
  INSERT INTO hr.leave_requests (tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f02',(SELECT id FROM hr.leave_types WHERE code = 'PCG'),
    '2026-12-10','2026-12-10','approved','a5000000-0000-0000-0000-000000000f02');
  RAISE EXCEPTION 'FALLO: autoaprobación';
EXCEPTION WHEN SQLSTATE 'HR006' THEN RAISE NOTICE 'OK nadie aprueba su propia ausencia';
END $$;
-- Incapacidad IGSS de Julia: exige constancia
DO $$ BEGIN
  INSERT INTO hr.leave_requests (tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04',(SELECT id FROM hr.leave_types WHERE code = 'IGSS'),
    '2026-12-14','2026-12-16','approved','a5000000-0000-0000-0000-000000000f01');
  RAISE EXCEPTION 'FALLO: incapacidad sin constancia';
EXCEPTION WHEN SQLSTATE 'HR005' THEN RAISE NOTICE 'OK una incapacidad IGSS exige la constancia';
END $$;
INSERT INTO hr.leave_requests (id, tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id, attachment_id, document_reference) VALUES
 ('a5000000-0000-0000-0000-000000003102','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04',
  (SELECT id FROM hr.leave_types WHERE code = 'IGSS'),'2026-12-14','2026-12-16','approved','a5000000-0000-0000-0000-000000000f01',
  'a5000000-0000-0000-0000-000000000a02','IGSS-SPS-123');
-- Suspensión disciplinaria: aprobación humana y acta
DO $$ BEGIN
  INSERT INTO hr.leave_requests (tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id, attachment_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04',(SELECT id FROM hr.leave_types WHERE code = 'SUSP'),
    '2026-12-18','2026-12-19','approved','a5000000-0000-0000-0000-000000000f01','a5000000-0000-0000-0000-000000000a03');
  RAISE EXCEPTION 'FALLO: suspensión sin aprobación humana';
EXCEPTION WHEN SQLSTATE 'HR002' THEN RAISE NOTICE 'OK una suspensión disciplinaria exige aprobación humana además del jefe';
END $$;
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a5000000-0000-0000-0000-000000000c03','aaaaaaaa-0000-0000-0000-000000000001','hr_leave','Suspensión de Julia 2 días','approved', now());
INSERT INTO hr.leave_requests (id, tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id, attachment_id, approval_request_id, reason) VALUES
 ('a5000000-0000-0000-0000-000000003103','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04',
  (SELECT id FROM hr.leave_types WHERE code = 'SUSP'),'2026-12-18','2026-12-19','approved','a5000000-0000-0000-0000-000000000f01',
  'a5000000-0000-0000-0000-000000000a03','a5000000-0000-0000-0000-000000000c03','Faltas reiteradas');
-- Permiso sin goce de Ivan (se descuenta en planilla) y permiso por horas de Julia
INSERT INTO hr.leave_requests (id, tenant_id, employee_id, leave_type_id, date_from, date_to, status, approved_by_employee_id) VALUES
 ('a5000000-0000-0000-0000-000000003104','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03',
  (SELECT id FROM hr.leave_types WHERE code = 'PSG'),'2026-12-21','2026-12-21','approved','a5000000-0000-0000-0000-000000000f02');
INSERT INTO hr.leave_requests (id, tenant_id, employee_id, leave_type_id, date_from, date_to, hours_count, status, approved_by_employee_id) VALUES
 ('a5000000-0000-0000-0000-000000003105','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f04',
  (SELECT id FROM hr.leave_types WHERE code = 'PCG'),'2026-12-22','2026-12-22',4,'approved','a5000000-0000-0000-0000-000000000f01');
INSERT INTO hr.leave_requests (id, tenant_id, employee_id, leave_type_id, date_from, date_to, status) VALUES
 ('a5000000-0000-0000-0000-000000003106','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000f03',
  (SELECT id FROM hr.leave_types WHERE code = 'PCG'),'2026-12-28','2026-12-28','pending');
DO $$ BEGIN
  UPDATE hr.leave_requests SET status = 'rejected' WHERE id = 'a5000000-0000-0000-0000-000000003106';
  RAISE EXCEPTION 'FALLO: rechazo sin motivo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un rechazo exige motivo';
END $$;
UPDATE hr.leave_requests SET status = 'rejected', rejection_reason = 'Cierre de mes' WHERE id = 'a5000000-0000-0000-0000-000000003106';
DO $$ BEGIN
  UPDATE hr.leave_requests SET date_to = '2026-12-13' WHERE id = 'a5000000-0000-0000-0000-000000003101';
  RAISE EXCEPTION 'FALLO: ausencia aprobada editable';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK una ausencia aprobada solo se cancela';
END $$;
DO $$ BEGIN
  IF (SELECT days_count FROM hr.leave_requests WHERE id = 'a5000000-0000-0000-0000-000000003105') <> 0.5 THEN
    RAISE EXCEPTION 'FALLO: permiso por horas'; END IF;
  PERFORM hr.refresh_employee_status('2026-12-18');
  IF (SELECT employee_status FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f04') <> 'suspended'
     OR (SELECT employee_status FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f03') <> 'active' THEN
    RAISE EXCEPTION 'FALLO: estado al 18-dic'; END IF;
  PERFORM hr.refresh_employee_status('2026-12-08');
  IF (SELECT employee_status FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f03') <> 'on_leave'
     OR (SELECT employee_status FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f04') <> 'active' THEN
    RAISE EXCEPTION 'FALLO: estado al 8-dic'; END IF;
  PERFORM hr.refresh_employee_status('2026-12-01');
  IF (SELECT employee_status FROM hr.employees WHERE id = 'a5000000-0000-0000-0000-000000000f05') <> 'terminated' THEN
    RAISE EXCEPTION 'FALLO: la baja no debe reactivarse'; END IF;
  RAISE NOTICE 'OK permiso de 4 horas = 0.5 días; estado del colaborador según ausencias aprobadas (suspendido / de licencia / activo)';
END $$;
\echo 'Asistencia y ausencias de diciembre:'
SELECT colaborador, turnos_programados AS turnos, dias_con_marca AS marcas, llegadas_tarde AS tardes, minutos_tarde AS min_tarde,
       faltas_sin_marca_ni_permiso AS faltas, dias_vacaciones AS vac, dias_permiso_con_goce AS pcg, dias_permiso_sin_goce AS psg,
       dias_incapacidad_igss AS igss, dias_suspension AS susp, horas_permiso AS horas, saldo_vacaciones_actual AS saldo_vac
  FROM analytics.v_hr_leave_and_attendance_summary WHERE mes = '2026-12-01' ORDER BY colaborador;
DO $$ DECLARE i record; j record; BEGIN
  SELECT * INTO i FROM analytics.v_hr_leave_and_attendance_summary WHERE mes = '2026-12-01' AND employee_id = 'a5000000-0000-0000-0000-000000000f03';
  SELECT * INTO j FROM analytics.v_hr_leave_and_attendance_summary WHERE mes = '2026-12-01' AND employee_id = 'a5000000-0000-0000-0000-000000000f04';
  IF i.turnos_programados <> 3 OR i.dias_con_marca <> 2 OR i.llegadas_tarde <> 1 OR i.minutos_tarde <> 25 OR i.faltas_sin_marca_ni_permiso <> 1
     OR i.dias_vacaciones <> 6 OR i.dias_permiso_sin_goce <> 1 OR i.saldo_vacaciones_actual <> 24 THEN
    RAISE EXCEPTION 'FALLO: resumen de Ivan %', i; END IF;
  IF j.llegadas_tarde <> 1 OR j.minutos_tarde <> 12 OR j.dias_incapacidad_igss <> 3 OR j.dias_suspension <> 2
     OR j.dias_permiso_con_goce <> 0.5 OR j.horas_permiso <> 4 THEN
    RAISE EXCEPTION 'FALLO: resumen de Julia %', j; END IF;
  RAISE NOTICE 'OK v_hr_leave_and_attendance_summary: turnos, marcas, tardanzas (tolerancia), faltas, vacaciones, permisos, incapacidad y suspensión';
END $$;

\echo '--- 30. Planilla de diciembre: desglose por concepto, provisiones y póliza:'
INSERT INTO hr.payroll_runs (id, tenant_id, period_from, period_to, pay_date, frequency) VALUES
 ('a5000000-0000-0000-0000-000000000901','aaaaaaaa-0000-0000-0000-000000000001','2026-12-01','2026-12-31','2026-12-31','mensual');
SELECT hr.build_payroll('a5000000-0000-0000-0000-000000000901') AS lineas_planilla \gset
INSERT INTO hr.payroll_line_details (tenant_id, payroll_run_id, employee_id, concept_id, amount, notes) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000901','a5000000-0000-0000-0000-000000000f01',
  (SELECT id FROM hr.pay_concepts WHERE code = 'ISR_EMPLEADO'),300,'Retención según proyección anual');
SELECT e.full_name, c.code, d.quantity, d.base_amount, d.amount
  FROM hr.payroll_line_details d JOIN hr.pay_concepts c ON c.id = d.concept_id JOIN hr.employees e ON e.id = d.employee_id
 WHERE d.payroll_run_id = 'a5000000-0000-0000-0000-000000000901' AND e.full_name IN ('Ivan Demo','Julia Demo')
 ORDER BY e.full_name, c.sort_order;
DO $$ DECLARE r hr.payroll_runs%ROWTYPE; g hr.payroll_lines%ROWTYPE; iv hr.payroll_lines%ROWTYPE; BEGIN
  SELECT * INTO r FROM hr.payroll_runs WHERE id = 'a5000000-0000-0000-0000-000000000901';
  SELECT * INTO g FROM hr.payroll_lines WHERE payroll_run_id = r.id AND employee_id = 'a5000000-0000-0000-0000-000000000f01';
  SELECT * INTO iv FROM hr.payroll_lines WHERE payroll_run_id = r.id AND employee_id = 'a5000000-0000-0000-0000-000000000f03';
  IF (SELECT count(*) FROM hr.payroll_lines WHERE payroll_run_id = r.id) <> 5 THEN RAISE EXCEPTION 'FALLO: líneas (esperadas 5: sin la baja ni personal sin compensación)'; END IF;
  IF g.base_salary <> 10000 OR g.incentive_bonus <> 250 OR g.igss_employee <> 483 OR g.isr_withheld <> 300 OR g.gross_pay <> 10250
     OR g.net_pay <> 9467 OR g.igss_employer <> 1067 OR g.irtra_intecap <> 200 THEN
    RAISE EXCEPTION 'FALLO: línea de Gabriela %', g; END IF;
  IF iv.base_salary <> 4400 OR iv.other_deductions <> 146.67 OR iv.igss_employee <> 205.44 OR iv.igss_employer <> 453.83 THEN
    RAISE EXCEPTION 'FALLO: línea de Ivan (permiso sin goce) %', iv; END IF;
  IF (SELECT amount FROM hr.payroll_line_details d JOIN hr.pay_concepts c ON c.id = d.concept_id
       WHERE d.payroll_run_id = r.id AND d.employee_id = 'a5000000-0000-0000-0000-000000000f04' AND c.code = 'DESC_SUSPENSION') <> 260
     OR (SELECT payroll_run_id FROM hr.leave_requests WHERE id = 'a5000000-0000-0000-0000-000000003103') <> r.id THEN
    RAISE EXCEPTION 'FALLO: descuento por suspensión de Julia'; END IF;
  IF r.total_gross <> 29150 OR r.total_deductions <> 2034.60 OR r.total_net <> 27115.40 OR r.total_employer_cost <> 41032.60 THEN
    RAISE EXCEPTION 'FALLO: totales de planilla %', r; END IF;
  RAISE NOTICE 'OK planilla dic: 5 líneas; IGSS 4.83/10.67 %%, IRTRA e INTECAP 1 %%, descuentos por permiso y suspensión; bruto 29,150, neto 27,115.40, costo patronal 41,032.60';
END $$;
DO $$ BEGIN
  IF (SELECT sum(d.amount) FROM hr.payroll_line_details d JOIN hr.pay_concepts c ON c.id = d.concept_id
       WHERE d.payroll_run_id = 'a5000000-0000-0000-0000-000000000901' AND c.concept_kind = 'provision') <> 8399.20 THEN
    RAISE EXCEPTION 'FALLO: provisiones del desglose'; END IF;
  RAISE NOTICE 'OK provisiones en el desglose: aguinaldo y Bono 14 8.33 %%, vacaciones 4.17 %%, indemnización 9.72 %% = Q8,399.20';
END $$;
-- Un concepto sin cuentas impide aprobar
INSERT INTO hr.payroll_line_details (id, tenant_id, payroll_run_id, employee_id, concept_id, amount) VALUES
 ('a5000000-0000-0000-0000-000000000902','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000901','a5000000-0000-0000-0000-000000000f06',
  (SELECT id FROM hr.pay_concepts WHERE code = 'COMISIONES'),100);
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status) VALUES
 ('a5000000-0000-0000-0000-000000000c04','aaaaaaaa-0000-0000-0000-000000000001','payroll_payment','Planilla diciembre 2026','pending');
DO $$ BEGIN
  UPDATE hr.payroll_runs SET status = 'approved', approval_request_id = 'a5000000-0000-0000-0000-000000000c04' WHERE id = 'a5000000-0000-0000-0000-000000000901';
  RAISE EXCEPTION 'FALLO: planilla aprobada con solicitud pendiente';
EXCEPTION WHEN SQLSTATE 'HR002' THEN RAISE NOTICE 'OK aprobar la planilla exige aprobación humana (payroll_payment)';
END $$;
UPDATE platform.approval_requests SET status = 'approved', responded_at = now() WHERE id = 'a5000000-0000-0000-0000-000000000c04';
DO $$ BEGIN
  UPDATE hr.payroll_runs SET status = 'approved', approval_request_id = 'a5000000-0000-0000-0000-000000000c04' WHERE id = 'a5000000-0000-0000-0000-000000000901';
  RAISE EXCEPTION 'FALLO: planilla con concepto sin cuenta aprobada';
EXCEPTION WHEN SQLSTATE 'HR009' THEN RAISE NOTICE 'OK no se aprueba una planilla con conceptos sin cuenta contable';
END $$;
DELETE FROM hr.payroll_line_details WHERE id = 'a5000000-0000-0000-0000-000000000902';
UPDATE hr.payroll_runs SET status = 'approved', approval_request_id = 'a5000000-0000-0000-0000-000000000c04' WHERE id = 'a5000000-0000-0000-0000-000000000901';
DO $$ BEGIN
  UPDATE hr.payroll_line_details SET amount = amount + 1 WHERE payroll_run_id = 'a5000000-0000-0000-0000-000000000901';
  RAISE EXCEPTION 'FALLO: desglose editable con planilla aprobada';
EXCEPTION WHEN SQLSTATE 'HR009' THEN RAISE NOTICE 'OK el desglose de una planilla aprobada no se modifica';
END $$;
DO $$ BEGIN
  PERFORM hr.build_payroll('a5000000-0000-0000-0000-000000000901');
  RAISE EXCEPTION 'FALLO: recalcular planilla aprobada';
EXCEPTION WHEN SQLSTATE 'HR009' THEN RAISE NOTICE 'OK una planilla aprobada no se recalcula';
END $$;
SELECT hr.sync_labor_provisions('a5000000-0000-0000-0000-000000000901') AS provisiones_enlazadas \gset
SELECT hr.build_payroll_journal('a5000000-0000-0000-0000-000000000901') AS poliza_planilla \gset
SELECT a.code, a.name, l.debit, l.credit FROM acct.journal_lines l JOIN fin.accounts a ON a.id = l.account_id
 WHERE l.journal_entry_id = :'poliza_planilla' ORDER BY l.line_no;
SELECT acct.post_entry(:'poliza_planilla') AS numero_poliza_planilla \gset
DO $$ DECLARE v_e uuid; BEGIN
  SELECT id INTO v_e FROM acct.journal_entries WHERE source_table = 'hr.payroll_runs' AND source_id = 'a5000000-0000-0000-0000-000000000901';
  IF (SELECT count(*) FROM hr.payroll_line_details WHERE payroll_run_id = 'a5000000-0000-0000-0000-000000000901' AND labor_provision_id IS NOT NULL) <> 20 THEN
    RAISE EXCEPTION 'FALLO: provisiones enlazadas'; END IF;
  IF (SELECT sum(debit) FROM acct.journal_lines WHERE journal_entry_id = v_e) <> 40625.93
     OR (SELECT sum(credit) FROM acct.journal_lines WHERE journal_entry_id = v_e) <> 40625.93
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = v_e AND account_id = 'a5000000-0000-0000-0000-000000000b05') <> 27115.40
     OR (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = v_e AND account_id = 'a5000000-0000-0000-0000-000000000b01') <> 27493.33
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = v_e AND account_id = 'a5000000-0000-0000-0000-000000000b06') <> 4261.47 THEN
    RAISE EXCEPTION 'FALLO: póliza de planilla'; END IF;
  IF (SELECT status FROM acct.journal_entries WHERE id = v_e) <> 'posted'
     OR (SELECT count(*) FROM acct.labor_provisions WHERE payroll_run_id = 'a5000000-0000-0000-0000-000000000901' AND status = 'posted' AND journal_entry_id = v_e) <> 20
     OR (SELECT sum(amount) FROM acct.labor_provisions WHERE payroll_run_id = 'a5000000-0000-0000-0000-000000000901') <> 8399.20
     OR (SELECT count(*) FROM hr.payroll_line_details WHERE payroll_run_id = 'a5000000-0000-0000-0000-000000000901' AND journal_entry_id = v_e)
        <> (SELECT count(*) FROM hr.payroll_line_details WHERE payroll_run_id = 'a5000000-0000-0000-0000-000000000901') THEN
    RAISE EXCEPTION 'FALLO: contabilización de la planilla y sus provisiones'; END IF;
  IF hr.build_payroll_journal('a5000000-0000-0000-0000-000000000901') <> v_e THEN RAISE EXCEPTION 'FALLO: póliza duplicada'; END IF;
  RAISE NOTICE 'OK póliza de planilla cuadrada (Q40,625.93), sueldos por pagar = neto Q27,115.40, 20 provisiones en acct.labor_provisions contabilizadas; idempotente';
END $$;

\echo '--- 31. Evaluaciones de desempeño (formatos, factores, tipos de respuesta, resultados):'
INSERT INTO hr.eval_templates (id, tenant_id, code, name, template_type, description) VALUES
 ('a5000000-0000-0000-0000-000000001001','aaaaaaaa-0000-0000-0000-000000000001','DESEMP','Evaluación de desempeño operativa','performance','Semestral, personal de piso');
INSERT INTO hr.eval_sections (id, tenant_id, template_id, name, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000001101','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','Competencias',1),
 ('a5000000-0000-0000-0000-000000001102','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','Objetivos',2);
INSERT INTO hr.eval_factors (id, tenant_id, template_id, section_id, code, name, factor_kind, response_type, weight_pct, is_required, max_selections, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000001201','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001101','SERV','Servicio al cliente','competencia','likert_1_5',20,true,NULL,1),
 ('a5000000-0000-0000-0000-000000001202','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001101','PUNT','Puntualidad sin faltas','competencia','yes_no',10,true,NULL,2),
 ('a5000000-0000-0000-0000-000000001203','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001102','VENTAS','Cumplimiento de meta de ventas (%)','objetivo','numeric_0_100',30,true,NULL,3),
 ('a5000000-0000-0000-0000-000000001204','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001101','CONOC','Conocimiento de la carta','competencia','single_choice',15,true,NULL,4),
 ('a5000000-0000-0000-0000-000000001205','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001101','CONDUCTAS','Conductas observadas','valor','multi_choice',15,true,3,5),
 ('a5000000-0000-0000-0000-000000001206','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001102','COMENT','Comentarios del evaluador','pregunta','text',0,false,NULL,6);
INSERT INTO hr.eval_factor_options (id, tenant_id, factor_id, label, score_pct, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000001301','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001204','Básico',40,1),
 ('a5000000-0000-0000-0000-000000001302','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001204','Intermedio',70,2),
 ('a5000000-0000-0000-0000-000000001303','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001204','Avanzado',100,3),
 ('a5000000-0000-0000-0000-000000001311','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001205','Trabajo en equipo',40,1),
 ('a5000000-0000-0000-0000-000000001312','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001205','Iniciativa',30,2),
 ('a5000000-0000-0000-0000-000000001313','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001205','Orden y limpieza',30,3),
 ('a5000000-0000-0000-0000-000000001314','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001205','Liderazgo',40,4);
DO $$ BEGIN
  INSERT INTO hr.eval_factors (tenant_id, template_id, section_id, code, name, response_type, weight_pct) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001001','a5000000-0000-0000-0000-000000001101','X','Texto con peso','text',5);
  RAISE EXCEPTION 'FALLO: factor de texto con peso';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un factor de texto no pondera';
END $$;
DO $$ BEGIN
  UPDATE hr.eval_templates SET status = 'active' WHERE id = 'a5000000-0000-0000-0000-000000001001';
  RAISE EXCEPTION 'FALLO: formato con pesos de 90 %%';
EXCEPTION WHEN SQLSTATE 'HR010' THEN RAISE NOTICE 'OK un formato solo se activa si los pesos suman 100 %%';
END $$;
UPDATE hr.eval_factors SET weight_pct = 30 WHERE id = 'a5000000-0000-0000-0000-000000001201';
UPDATE hr.eval_templates SET status = 'active' WHERE id = 'a5000000-0000-0000-0000-000000001001';
DO $$ BEGIN
  UPDATE hr.eval_factors SET weight_pct = 25 WHERE id = 'a5000000-0000-0000-0000-000000001201';
  RAISE EXCEPTION 'FALLO: factor editable en formato activo';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK la estructura de un formato activo no cambia (se versiona)';
END $$;
INSERT INTO hr.eval_templates (id, tenant_id, code, version, name, template_type) VALUES
 ('a5000000-0000-0000-0000-000000001002','aaaaaaaa-0000-0000-0000-000000000001','DESEMP',2,'Evaluación de desempeño v2','performance');
DO $$ BEGIN
  INSERT INTO hr.performance_cycles (tenant_id, code, name, template_id, period_start, period_end, status) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','X','Ciclo con borrador','a5000000-0000-0000-0000-000000001002','2026-07-01','2026-12-31','open');
  RAISE EXCEPTION 'FALLO: ciclo abierto con formato en borrador';
EXCEPTION WHEN SQLSTATE 'HR010' THEN RAISE NOTICE 'OK un ciclo solo se abre con un formato activo';
END $$;
INSERT INTO hr.performance_cycles (id, tenant_id, code, name, template_id, period_start, period_end, review_due_date, status) VALUES
 ('a5000000-0000-0000-0000-000000001401','aaaaaaaa-0000-0000-0000-000000000001','2026-S2','Segundo semestre 2026','a5000000-0000-0000-0000-000000001001','2026-07-01','2026-12-31','2027-01-15','open');
DO $$ BEGIN
  INSERT INTO hr.performance_reviews (tenant_id, cycle_id, employee_id, evaluator_employee_id, evaluator_role) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001401','a5000000-0000-0000-0000-000000000f03','a5000000-0000-0000-0000-000000000f01','manager');
  RAISE EXCEPTION 'FALLO: evaluador que no es el jefe';
EXCEPTION WHEN SQLSTATE 'HR006' THEN RAISE NOTICE 'OK la evaluación de jefe la hace el jefe inmediato registrado';
END $$;
DO $$ BEGIN
  INSERT INTO hr.performance_reviews (tenant_id, cycle_id, employee_id, evaluator_employee_id, evaluator_role) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001401','a5000000-0000-0000-0000-000000000f03','a5000000-0000-0000-0000-000000000f02','self');
  RAISE EXCEPTION 'FALLO: autoevaluación de otro';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK la autoevaluación la hace el mismo colaborador';
END $$;
INSERT INTO hr.performance_reviews (id, tenant_id, cycle_id, employee_id, evaluator_employee_id, evaluator_role) VALUES
 ('a5000000-0000-0000-0000-000000001501','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001401','a5000000-0000-0000-0000-000000000f03','a5000000-0000-0000-0000-000000000f02','manager'),
 ('a5000000-0000-0000-0000-000000001502','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001401','a5000000-0000-0000-0000-000000000f03','a5000000-0000-0000-0000-000000000f03','self'),
 ('a5000000-0000-0000-0000-000000001503','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001401','a5000000-0000-0000-0000-000000000f04','a5000000-0000-0000-0000-000000000f01','manager');
-- Jefe → Ivan: likert 4, sí, 82, Avanzado, 2 conductas, comentario
INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, numeric_value, bool_value, option_id, text_value) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001201',4,NULL,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001202',NULL,true,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001203',82,NULL,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001204',NULL,NULL,'a5000000-0000-0000-0000-000000001303',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001205',NULL,NULL,'a5000000-0000-0000-0000-000000001311',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001205',NULL,NULL,'a5000000-0000-0000-0000-000000001312',NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001206',NULL,NULL,NULL,'Buen manejo de la barra en noches de evento');
DO $$ BEGIN
  INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, numeric_value) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001201',6);
  RAISE EXCEPTION 'FALLO: likert 6';
EXCEPTION WHEN SQLSTATE 'HR011' THEN RAISE NOTICE 'OK likert acepta solo 1 a 5';
END $$;
DO $$ BEGIN
  INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, numeric_value) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001202',1);
  RAISE EXCEPTION 'FALLO: sí/no con número';
EXCEPTION WHEN SQLSTATE 'HR011' THEN RAISE NOTICE 'OK sí/no exige un valor booleano';
END $$;
DO $$ BEGIN
  INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, option_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001501','a5000000-0000-0000-0000-000000001204','a5000000-0000-0000-0000-000000001301');
  RAISE EXCEPTION 'FALLO: dos opciones en selección única';
EXCEPTION WHEN SQLSTATE 'HR011' THEN RAISE NOTICE 'OK selección única admite una sola opción';
END $$;
DO $$ BEGIN
  INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, option_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001205','a5000000-0000-0000-0000-000000001303');
  RAISE EXCEPTION 'FALLO: opción de otro factor';
EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK la opción debe pertenecer al factor (llave foránea compuesta)';
END $$;
DO $$ BEGIN
  INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, numeric_value) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001201',5);
  UPDATE hr.performance_reviews SET status = 'submitted' WHERE id = 'a5000000-0000-0000-0000-000000001502';
  RAISE EXCEPTION 'FALLO: evaluación incompleta enviada';
EXCEPTION WHEN SQLSTATE 'HR012' THEN RAISE NOTICE 'OK no se envía una evaluación con factores obligatorios sin responder';
END $$;
UPDATE hr.performance_reviews SET status = 'submitted', comments = 'Cumple y apoya al equipo', action_plan = 'Curso de coctelería avanzada'
 WHERE id = 'a5000000-0000-0000-0000-000000001501';
DO $$ DECLARE r hr.performance_reviews%ROWTYPE; BEGIN
  SELECT * INTO r FROM hr.performance_reviews WHERE id = 'a5000000-0000-0000-0000-000000001501';
  IF r.score_pct <> 82.60 OR r.total_score <> 82.60 OR r.rating_label <> 'Cumple' OR r.submitted_at IS NULL THEN
    RAISE EXCEPTION 'FALLO: puntaje ponderado %', r; END IF;
  RAISE NOTICE 'OK puntaje ponderado 82.60 = (30×75 + 10×100 + 30×82 + 15×100 + 15×70) / 100 → «Cumple»';
END $$;
DO $$ BEGIN
  UPDATE hr.performance_review_answers SET numeric_value = 5 WHERE review_id = 'a5000000-0000-0000-0000-000000001501' AND factor_id = 'a5000000-0000-0000-0000-000000001201';
  RAISE EXCEPTION 'FALLO: respuesta editable tras enviar';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK las respuestas de una evaluación enviada no cambian';
END $$;
UPDATE hr.performance_reviews SET status = 'acknowledged', employee_comments = 'De acuerdo' WHERE id = 'a5000000-0000-0000-0000-000000001501';
-- Autoevaluación de Ivan (opción múltiple con tope de 100) y evaluación de Julia
INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, numeric_value, bool_value, option_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001201',5,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001202',NULL,true,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001203',90,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001204',NULL,NULL,'a5000000-0000-0000-0000-000000001303'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001205',NULL,NULL,'a5000000-0000-0000-0000-000000001311'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001205',NULL,NULL,'a5000000-0000-0000-0000-000000001314'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001205',NULL,NULL,'a5000000-0000-0000-0000-000000001312');
DO $$ BEGIN
  INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, option_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001502','a5000000-0000-0000-0000-000000001205','a5000000-0000-0000-0000-000000001313');
  RAISE EXCEPTION 'FALLO: más opciones que el máximo';
EXCEPTION WHEN SQLSTATE 'HR011' THEN RAISE NOTICE 'OK opción múltiple respeta el máximo de selecciones (3)';
END $$;
UPDATE hr.performance_reviews SET status = 'submitted' WHERE id = 'a5000000-0000-0000-0000-000000001502';
INSERT INTO hr.performance_review_answers (tenant_id, review_id, factor_id, numeric_value, bool_value, option_id) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001503','a5000000-0000-0000-0000-000000001201',3,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001503','a5000000-0000-0000-0000-000000001202',NULL,false,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001503','a5000000-0000-0000-0000-000000001203',60,NULL,NULL),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001503','a5000000-0000-0000-0000-000000001204',NULL,NULL,'a5000000-0000-0000-0000-000000001301'),
 ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000001503','a5000000-0000-0000-0000-000000001205',NULL,NULL,'a5000000-0000-0000-0000-000000001313');
UPDATE hr.performance_reviews SET status = 'submitted' WHERE id = 'a5000000-0000-0000-0000-000000001503';
SELECT ciclo, departamento, colaborador, puntaje_jefe, puntaje_autoevaluacion AS auto, puntaje_final, calificacion_final, brecha_auto_vs_jefe AS brecha,
       promedio_departamento, posicion_en_departamento AS pos, acuse_del_colaborador AS acuse
  FROM analytics.v_hr_performance_summary ORDER BY colaborador;
DO $$ DECLARE i record; j record; BEGIN
  SELECT * INTO i FROM analytics.v_hr_performance_summary WHERE employee_id = 'a5000000-0000-0000-0000-000000000f03';
  SELECT * INTO j FROM analytics.v_hr_performance_summary WHERE employee_id = 'a5000000-0000-0000-0000-000000000f04';
  IF i.puntaje_jefe <> 82.60 OR i.puntaje_autoevaluacion <> 97.00 OR i.puntaje_final <> 82.60 OR i.calificacion_final <> 'Cumple'
     OR i.brecha_auto_vs_jefe <> 14.40 OR NOT i.acuse_del_colaborador OR i.evaluaciones_enviadas <> 2 OR i.departamento <> 'Barra' OR i.posicion_en_departamento <> 1 THEN
    RAISE EXCEPTION 'FALLO: resultados de Ivan %', i; END IF;
  IF j.puntaje_final <> 43.50 OR j.calificacion_final <> 'No cumple' OR j.departamento <> 'Cocina' OR j.acuse_del_colaborador THEN
    RAISE EXCEPTION 'FALLO: resultados de Julia %', j; END IF;
  RAISE NOTICE 'OK v_hr_performance_summary: jefe 82.60, autoevaluación 97.00 (múltiple con tope 100), brecha 14.40, Julia 43.50 «No cumple»';
END $$;

\echo '--- 32. Clima laboral (encuesta anónima, multi-respuesta y umbral de anonimato):'
INSERT INTO hr.climate_templates (id, tenant_id, code, name) VALUES
 ('a5000000-0000-0000-0000-000000002001','aaaaaaaa-0000-0000-0000-000000000001','CLIMA','Encuesta de clima laboral');
INSERT INTO hr.climate_dimensions (id, tenant_id, template_id, code, name, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000002101','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','liderazgo','Liderazgo',1),
 ('a5000000-0000-0000-0000-000000002102','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','comunicacion','Comunicación',2),
 ('a5000000-0000-0000-0000-000000002103','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','ambiente','Ambiente',3),
 ('a5000000-0000-0000-0000-000000002104','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','compensacion','Compensación',4),
 ('a5000000-0000-0000-0000-000000002105','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','crecimiento','Crecimiento',5);
INSERT INTO hr.climate_questions (id, tenant_id, template_id, dimension_id, code, question_text, response_type, allow_multiple, max_selections, is_required, is_reverse_scored, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000002201','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','a5000000-0000-0000-0000-000000002101','Q1','Mi jefe me da retroalimentación útil','likert_1_5',false,NULL,true,false,1),
 ('a5000000-0000-0000-0000-000000002202','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','a5000000-0000-0000-0000-000000002102','Q2','Me entero a tiempo de los cambios','likert_1_5',false,NULL,true,false,2),
 ('a5000000-0000-0000-0000-000000002203','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','a5000000-0000-0000-0000-000000002103','Q3','Pienso con frecuencia en renunciar','likert_1_5',false,NULL,true,true,3),
 ('a5000000-0000-0000-0000-000000002204','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','a5000000-0000-0000-0000-000000002105','Q4','¿Qué beneficios valorás más? (máximo 2)','multi_choice',true,2,true,false,4),
 ('a5000000-0000-0000-0000-000000002205','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001',NULL,'Q5','¿Recomendarías este lugar para trabajar? (0-10)','nps_0_10',false,NULL,true,false,5),
 ('a5000000-0000-0000-0000-000000002206','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','a5000000-0000-0000-0000-000000002104','Q6','Mi salario frente al mercado es','single_choice',false,NULL,true,false,6),
 ('a5000000-0000-0000-0000-000000002207','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001',NULL,'Q7','¿Qué mejorarías?','text',false,NULL,false,false,7);
DO $$ BEGIN
  INSERT INTO hr.climate_questions (tenant_id, template_id, code, question_text, response_type, allow_multiple) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002001','QX','Likert múltiple','likert_1_5',true);
  RAISE EXCEPTION 'FALLO: likert con respuesta múltiple';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK allow_multiple solo en preguntas de opción múltiple';
END $$;
INSERT INTO hr.climate_question_options (id, tenant_id, question_id, label, numeric_value, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000002301','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002204','Capacitación',NULL,1);
DO $$ BEGIN
  UPDATE hr.climate_templates SET status = 'active' WHERE id = 'a5000000-0000-0000-0000-000000002001';
  RAISE EXCEPTION 'FALLO: formato con pregunta de una opción';
EXCEPTION WHEN SQLSTATE 'HR010' THEN RAISE NOTICE 'OK un formato de clima no se activa con preguntas de opción incompletas';
END $$;
INSERT INTO hr.climate_question_options (id, tenant_id, question_id, label, numeric_value, sort_order) VALUES
 ('a5000000-0000-0000-0000-000000002302','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002204','Horario flexible',NULL,2),
 ('a5000000-0000-0000-0000-000000002303','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002204','Bonos',NULL,3),
 ('a5000000-0000-0000-0000-000000002304','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002204','Comida',NULL,4),
 ('a5000000-0000-0000-0000-000000002311','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002206','Bajo',1,1),
 ('a5000000-0000-0000-0000-000000002312','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002206','Justo',3,2),
 ('a5000000-0000-0000-0000-000000002313','aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002206','Competitivo',5,3);
UPDATE hr.climate_templates SET status = 'active' WHERE id = 'a5000000-0000-0000-0000-000000002001';
DO $$ BEGIN
  INSERT INTO hr.climate_surveys (tenant_id, code, name, template_id, opens_at, closes_at, is_anonymous, min_group_size) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','X','Umbral bajo','a5000000-0000-0000-0000-000000002001','2026-12-01','2026-12-15',true,2);
  RAISE EXCEPTION 'FALLO: encuesta anónima con umbral 2';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK una encuesta anónima exige un umbral de al menos 3 personas';
END $$;
INSERT INTO hr.climate_surveys (id, tenant_id, code, name, template_id, opens_at, closes_at, status) VALUES
 ('a5000000-0000-0000-0000-000000002401','aaaaaaaa-0000-0000-0000-000000000001','CLIMA-2026','Clima 2026','a5000000-0000-0000-0000-000000002001','2026-12-01','2026-12-15','open');
DO $$ BEGIN
  INSERT INTO hr.climate_responses (tenant_id, survey_id, department_id, respondent_hash, employee_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002401','a5000000-0000-0000-0000-000000000d02',
    hr.climate_respondent_hash('a5000000-0000-0000-0000-000000002401','a5000000-0000-0000-0000-000000000f03','secreto-del-servidor'),
    'a5000000-0000-0000-0000-000000000f03');
  RAISE EXCEPTION 'FALLO: respuesta anónima con colaborador';
EXCEPTION WHEN SQLSTATE 'HR013' THEN RAISE NOTICE 'OK una respuesta anónima nunca guarda al colaborador';
END $$;
-- 5 respuestas: 3 de Barra y 2 de Cocina
INSERT INTO hr.climate_responses (id, tenant_id, survey_id, department_id, respondent_hash)
SELECT x.id::uuid, 'aaaaaaaa-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000002401', x.dep::uuid,
       hr.climate_respondent_hash('a5000000-0000-0000-0000-000000002401', x.emp::uuid, 'secreto-del-servidor')
  FROM (VALUES ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000000d02','a5000000-0000-0000-0000-000000000f03'),
               ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000000d02','a5000000-0000-0000-0000-000000000f02'),
               ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000000d02','a5000000-0000-0000-0000-000000000f06'),
               ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000000d03','a5000000-0000-0000-0000-000000000f04'),
               ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000000d03','a5000000-0000-0000-0000-000000000f01')) x(id, dep, emp);
DO $$ BEGIN
  INSERT INTO hr.climate_responses (tenant_id, survey_id, department_id, respondent_hash) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002401','a5000000-0000-0000-0000-000000000d02',
    hr.climate_respondent_hash('a5000000-0000-0000-0000-000000002401','a5000000-0000-0000-0000-000000000f03','secreto-del-servidor'));
  RAISE EXCEPTION 'FALLO: respuesta duplicada';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK la huella anónima impide que una persona responda dos veces';
END $$;
-- Respuestas: (Q1, Q2, Q3 inversa, Q4 múltiple, Q5 NPS, Q6 única, Q7 abierta)
INSERT INTO hr.climate_response_answers (tenant_id, response_id, question_id, numeric_value, option_id, text_value)
SELECT 'aaaaaaaa-0000-0000-0000-000000000001', a.r::uuid, a.q::uuid, a.v, a.o::uuid, a.t
  FROM (VALUES
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002201',5,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002202',4,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002203',2,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002301',NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002303',NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002205',9,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002206',NULL,'a5000000-0000-0000-0000-000000002312',NULL),
   ('a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002207',NULL,NULL,'Más capacitación'),
   ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002201',4,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002202',3,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002203',1,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002301',NULL),
   ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002205',10,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002206',NULL,'a5000000-0000-0000-0000-000000002313',NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002201',3,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002202',2,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002203',4,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002302',NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002301',NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002205',6,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002503','a5000000-0000-0000-0000-000000002206',NULL,'a5000000-0000-0000-0000-000000002311',NULL),
   ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000002201',2,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000002202',2,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000002203',5,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002303',NULL),
   ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000002205',5,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002504','a5000000-0000-0000-0000-000000002206',NULL,'a5000000-0000-0000-0000-000000002311',NULL),
   ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000002201',5,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000002202',5,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000002203',1,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000002204',NULL,'a5000000-0000-0000-0000-000000002304',NULL),
   ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000002205',8,NULL,NULL),
   ('a5000000-0000-0000-0000-000000002505','a5000000-0000-0000-0000-000000002206',NULL,'a5000000-0000-0000-0000-000000002312',NULL)
  ) AS a(r, q, v, o, t);
DO $$ BEGIN
  INSERT INTO hr.climate_response_answers (tenant_id, response_id, question_id, option_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002501','a5000000-0000-0000-0000-000000002204','a5000000-0000-0000-0000-000000002304');
  RAISE EXCEPTION 'FALLO: tercera opción con máximo 2';
EXCEPTION WHEN SQLSTATE 'HR011' THEN RAISE NOTICE 'OK multi-respuesta respeta el máximo de opciones (2)';
END $$;
DO $$ BEGIN
  INSERT INTO hr.climate_response_answers (tenant_id, response_id, question_id, option_id) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002204','a5000000-0000-0000-0000-000000002301');
  RAISE EXCEPTION 'FALLO: misma opción dos veces';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK una opción se marca una sola vez por encuestado';
END $$;
DO $$ BEGIN
  INSERT INTO hr.climate_response_answers (tenant_id, response_id, question_id, numeric_value) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002201',3);
  RAISE EXCEPTION 'FALLO: dos respuestas a una pregunta de escala';
EXCEPTION WHEN SQLSTATE 'HR014' THEN RAISE NOTICE 'OK una pregunta de escala admite una sola respuesta por encuestado';
END $$;
DO $$ BEGIN
  INSERT INTO hr.climate_response_answers (tenant_id, response_id, question_id, numeric_value) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002205',11);
  RAISE EXCEPTION 'FALLO: NPS 11';
EXCEPTION WHEN SQLSTATE 'HR011' THEN RAISE NOTICE 'OK NPS acepta enteros de 0 a 10';
END $$;
DO $$ BEGIN
  DELETE FROM hr.climate_response_answers WHERE response_id = 'a5000000-0000-0000-0000-000000002505' AND question_id = 'a5000000-0000-0000-0000-000000002206';
  UPDATE hr.climate_responses SET status = 'submitted' WHERE id = 'a5000000-0000-0000-0000-000000002505';
  RAISE EXCEPTION 'FALLO: respuesta incompleta enviada';
EXCEPTION WHEN SQLSTATE 'HR012' THEN RAISE NOTICE 'OK no se envía una encuesta con preguntas obligatorias sin responder';
END $$;
UPDATE hr.climate_responses SET status = 'submitted' WHERE survey_id = 'a5000000-0000-0000-0000-000000002401';
DO $$ BEGIN
  INSERT INTO hr.climate_response_answers (tenant_id, response_id, question_id, text_value) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002502','a5000000-0000-0000-0000-000000002207','tarde');
  RAISE EXCEPTION 'FALLO: respuesta enviada editable';
EXCEPTION WHEN SQLSTATE 'HR003' THEN RAISE NOTICE 'OK una respuesta enviada es inmutable';
END $$;
UPDATE hr.climate_surveys SET status = 'closed' WHERE id = 'a5000000-0000-0000-0000-000000002401';
DO $$ BEGIN
  INSERT INTO hr.climate_responses (tenant_id, survey_id, respondent_hash) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002401', repeat('a', 64));
  RAISE EXCEPTION 'FALLO: respuesta en encuesta cerrada';
EXCEPTION WHEN SQLSTATE 'HR013' THEN RAISE NOTICE 'OK no se responde una encuesta cerrada';
END $$;
INSERT INTO hr.climate_surveys (id, tenant_id, code, name, template_id, opens_at, closes_at, is_anonymous, min_group_size, status) VALUES
 ('a5000000-0000-0000-0000-000000002402','aaaaaaaa-0000-0000-0000-000000000001','PULSO-NOM','Pulso nominal','a5000000-0000-0000-0000-000000002001','2026-12-01','2026-12-31',false,1,'open');
DO $$ BEGIN
  INSERT INTO hr.climate_responses (tenant_id, survey_id, respondent_hash) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000002402', repeat('b', 64));
  RAISE EXCEPTION 'FALLO: encuesta nominal sin colaborador';
EXCEPTION WHEN SQLSTATE 'HR013' THEN RAISE NOTICE 'OK una encuesta nominal exige al colaborador';
END $$;
SELECT nivel, segmento, coalesce(codigo_pregunta, codigo_dimension) AS item, encuestados_grupo AS grupo, encuestados, promedio_valor, puntaje_0_100,
       favorables_pct, nps, distribucion_opciones, respuestas_abiertas
  FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' ORDER BY segmento DESC, nivel DESC, item;
DO $$ DECLARE t1 record; b1 record; t5 record; b5 record; t4 record; amb record; t6 record; BEGIN
  SELECT * INTO t1 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'TOTAL' AND codigo_pregunta = 'Q1';
  SELECT * INTO b1 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'Barra' AND codigo_pregunta = 'Q1';
  SELECT * INTO t5 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'TOTAL' AND codigo_pregunta = 'Q5';
  SELECT * INTO b5 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'Barra' AND codigo_pregunta = 'Q5';
  SELECT * INTO t4 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'TOTAL' AND codigo_pregunta = 'Q4';
  SELECT * INTO t6 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'TOTAL' AND codigo_pregunta = 'Q6';
  SELECT * INTO amb FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'TOTAL' AND nivel = 'dimension' AND codigo_dimension = 'ambiente';
  IF t1.encuestados <> 5 OR t1.promedio_valor <> 3.80 OR t1.puntaje_0_100 <> 70.00 OR t1.favorables_pct <> 60.00 THEN
    RAISE EXCEPTION 'FALLO: Q1 total %', t1; END IF;
  IF b1.encuestados_grupo <> 3 OR b1.promedio_valor <> 4.00 OR b1.puntaje_0_100 <> 75.00 OR b1.favorables_pct <> 66.67 THEN
    RAISE EXCEPTION 'FALLO: Q1 barra %', b1; END IF;
  IF t5.nps <> 0.00 OR b5.nps <> 33.33 THEN RAISE EXCEPTION 'FALLO: NPS % %', t5.nps, b5.nps; END IF;
  IF t4.encuestados <> 5 OR t4.distribucion_opciones <> '{"Capacitación":3,"Bonos":2,"Horario flexible":1,"Comida":1}'::jsonb THEN
    RAISE EXCEPTION 'FALLO: multi-respuesta %', t4; END IF;
  IF t6.promedio_valor <> 2.60 OR t6.distribucion_opciones <> '{"Bajo":2,"Justo":2,"Competitivo":1}'::jsonb THEN
    RAISE EXCEPTION 'FALLO: selección única %', t6; END IF;
  IF amb.puntaje_0_100 <> 60.00 OR amb.favorables_pct <> 60.00 THEN RAISE EXCEPTION 'FALLO: dimensión ambiente (pregunta inversa) %', amb; END IF;
  IF EXISTS (SELECT 1 FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'Cocina') THEN
    RAISE EXCEPTION 'FALLO: se muestran resultados de un grupo de 2 personas'; END IF;
  IF (SELECT respuestas_abiertas FROM analytics.v_hr_climate_results WHERE encuesta = 'CLIMA-2026' AND segmento = 'TOTAL' AND codigo_pregunta = 'Q7') <> 1 THEN
    RAISE EXCEPTION 'FALLO: conteo de respuestas abiertas'; END IF;
  RAISE NOTICE 'OK v_hr_climate_results: promedios, favorables, NPS, distribución multi-respuesta, pregunta inversa y dimensión';
  RAISE NOTICE 'OK anonimato: Cocina (2 respuestas) queda oculta por debajo del umbral de 3; el total y Barra sí se muestran';
END $$;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM platform.audit_log WHERE schema_name = 'hr' AND table_name IN ('climate_responses','climate_response_answers'))
     OR EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'hr' AND table_name = 'climate_responses' AND column_name IN ('created_at','updated_at')) THEN
    RAISE EXCEPTION 'FALLO: rastro que puede romper el anonimato'; END IF;
  IF NOT EXISTS (SELECT 1 FROM platform.audit_log WHERE schema_name = 'hr' AND table_name = 'employee_movements') THEN
    RAISE EXCEPTION 'FALLO: los movimientos de personal deben auditarse'; END IF;
  RAISE NOTICE 'OK las respuestas de clima no dejan rastro en la bitácora ni hora exacta; los movimientos de personal sí se auditan';
END $$;

\echo '--- 33. Plantilla y organigrama:'
SELECT ruta_departamento, puesto, reporta_a_puesto, plazas_autorizadas AS plazas, activos, plantilla_total AS plantilla, vacantes,
       masa_salarial_mensual AS masa, masa_salarial_total_mensual AS masa_total
  FROM analytics.v_hr_org_headcount WHERE codigo_departamento IS NOT NULL ORDER BY ruta_departamento, nivel_jerarquico;
DO $$ DECLARE bart record; coci record; ger record; BEGIN
  SELECT * INTO bart FROM analytics.v_hr_org_headcount WHERE codigo_puesto = 'BART';
  SELECT * INTO coci FROM analytics.v_hr_org_headcount WHERE codigo_puesto = 'COCI';
  SELECT * INTO ger  FROM analytics.v_hr_org_headcount WHERE codigo_puesto = 'GER';
  IF bart.plantilla_total <> 2 OR bart.plazas_autorizadas <> 3 OR bart.vacantes <> 1 OR bart.masa_salarial_mensual <> 8000
     OR bart.masa_salarial_total_mensual <> 8500 OR bart.ruta_departamento <> 'Operaciones > Barra' OR bart.reporta_a_puesto <> 'Jefe de barra'
     OR bart.sucursal <> 'Principal' THEN
    RAISE EXCEPTION 'FALLO: plantilla de bartenders %', bart; END IF;
  IF coci.plantilla_total <> 1 OR coci.vacantes <> 1 OR coci.masa_salarial_mensual <> 3900 THEN
    RAISE EXCEPTION 'FALLO: plantilla de cocina (la baja no cuenta) %', coci; END IF;
  IF ger.masa_salarial_mensual <> 10000 OR ger.nivel_departamento <> 1 OR ger.vacantes <> 0 THEN RAISE EXCEPTION 'FALLO: gerencia %', ger; END IF;
  RAISE NOTICE 'OK v_hr_org_headcount: ruta del organigrama, plazas, vacantes y masa salarial (Bartender 2/3, Q8,000 + Q500 bonificación)';
END $$;

-- Acceso por módulo (v2.3): sin el módulo hr no se ve nada de personas
SELECT set_config('app.modules','fin,acct,pos,inv',false) \gset
DO $$ DECLARE n bigint; BEGIN
  SELECT (SELECT count(*) FROM hr.departments) + (SELECT count(*) FROM hr.job_positions) + (SELECT count(*) FROM hr.job_descriptions)
       + (SELECT count(*) FROM hr.employee_movements) + (SELECT count(*) FROM hr.pay_concepts) + (SELECT count(*) FROM hr.employee_compensation)
       + (SELECT count(*) FROM hr.shift_templates) + (SELECT count(*) FROM hr.leave_types) + (SELECT count(*) FROM hr.vacation_balances)
       + (SELECT count(*) FROM hr.leave_requests) + (SELECT count(*) FROM hr.payroll_line_details) + (SELECT count(*) FROM hr.eval_templates)
       + (SELECT count(*) FROM hr.eval_sections) + (SELECT count(*) FROM hr.eval_factors) + (SELECT count(*) FROM hr.eval_factor_options)
       + (SELECT count(*) FROM hr.performance_cycles) + (SELECT count(*) FROM hr.performance_reviews) + (SELECT count(*) FROM hr.performance_review_answers)
       + (SELECT count(*) FROM hr.climate_templates) + (SELECT count(*) FROM hr.climate_dimensions) + (SELECT count(*) FROM hr.climate_questions)
       + (SELECT count(*) FROM hr.climate_question_options) + (SELECT count(*) FROM hr.climate_surveys) + (SELECT count(*) FROM hr.climate_responses)
       + (SELECT count(*) FROM hr.climate_response_answers) + (SELECT count(*) FROM hr.employees)
       + (SELECT count(*) FROM analytics.v_hr_org_headcount) + (SELECT count(*) FROM analytics.v_hr_leave_and_attendance_summary)
       + (SELECT count(*) FROM analytics.v_hr_performance_summary) + (SELECT count(*) FROM analytics.v_hr_climate_results) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: sin módulo hr se ven % filas de personas', n; END IF;
  RAISE NOTICE 'OK sin el módulo hr no se ve ninguna de las 25 tablas nuevas, el expediente ni las 4 vistas de personas';
END $$;
SELECT set_config('app.modules','*',false) \gset
DO $$ BEGIN
  INSERT INTO platform.tenant_agents (tenant_id, name, agent_kind, api_key_prefix, api_key_hash, allowed_modules)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Reservas3','public','pk_test3','hash',ARRAY['hr']);
  RAISE EXCEPTION 'FALLO: agente público con acceso a personas';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un agente público nunca recibe el módulo hr';
END $$;

-- =====================================================================
\echo '--- 34. CRM: tipos de cliente, embudo de bodas, prospecto → cliente → negocio:'
SELECT set_config('app.modules','*',false), set_config('app.actor_type','agent',false) \gset
INSERT INTO fin.accounts (id, tenant_id, code, name, account_class) VALUES
 ('a6000000-0000-0000-0000-000000000b01','aaaaaaaa-0000-0000-0000-000000000001','2.1.40','Anticipos de clientes','liability'),
 ('a6000000-0000-0000-0000-000000000b02','aaaaaaaa-0000-0000-0000-000000000001','5.4.01','Mano de obra de eventos','cogs'),
 ('a6000000-0000-0000-0000-000000000b03','aaaaaaaa-0000-0000-0000-000000000001','5.4.02','Viáticos de eventos','cogs'),
 ('a6000000-0000-0000-0000-000000000b04','aaaaaaaa-0000-0000-0000-000000000001','5.4.03','Alquiler y mobiliario de eventos','cogs');
SELECT crm.seed_posting_rules('2026-01-01') AS reglas_crm \gset
SELECT crm.seed_posting_rules('2026-01-01') AS reglas_crm_repetidas \gset

INSERT INTO crm.pipelines (id, tenant_id, code, name, industry) VALUES
 ('a6000000-0000-0000-0000-000000000101','aaaaaaaa-0000-0000-0000-000000000001','bodas','Bodas y eventos privados','eventos');
INSERT INTO crm.pipeline_stages (id, tenant_id, pipeline_id, code, name, sort_order, win_probability_pct, stage_kind, sla_days) VALUES
 ('a6000000-0000-0000-0000-000000000111','aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','nuevo','Contacto inicial',1,10,'open',2),
 ('a6000000-0000-0000-0000-000000000112','aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','degustacion','Visita y degustación',2,30,'open',7),
 ('a6000000-0000-0000-0000-000000000113','aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','cotizado','Cotización enviada',3,50,'open',10),
 ('a6000000-0000-0000-0000-000000000114','aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','negociacion','Negociación',4,70,'open',7),
 ('a6000000-0000-0000-0000-000000000115','aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','ganado','Contrato firmado',5,100,'won',NULL),
 ('a6000000-0000-0000-0000-000000000116','aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','perdido','Perdido',6,0,'lost',NULL);
DO $$ BEGIN
  INSERT INTO crm.pipeline_stages (tenant_id, pipeline_id, code, name, sort_order, win_probability_pct, stage_kind) VALUES
   ('aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000101','ganado2','Ganado mal',7,80,'won');
  RAISE EXCEPTION 'FALLO: etapa ganada con probabilidad distinta de 100';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK una etapa ganada vale 100 %% y una perdida 0 %%';
END $$;
INSERT INTO crm.customer_types (id, tenant_id, code, name, default_pipeline_id, default_payment_plan, max_discount_pct) VALUES
 ('a6000000-0000-0000-0000-000000000201','aaaaaaaa-0000-0000-0000-000000000001','boda','Boda / novios','a6000000-0000-0000-0000-000000000101',
  '[{"label":"Anticipo de reserva","kind":"anticipo","pct":50,"days_after_signature":0},
    {"label":"Segundo pago","kind":"abono","pct":30,"days_before_service":30},
    {"label":"Saldo","kind":"saldo","pct":20,"days_before_service":7}]', 10),
 ('a6000000-0000-0000-0000-000000000202','aaaaaaaa-0000-0000-0000-000000000001','corporativo','Empresa / corporativo',NULL,'[]',5);

-- Prospectos: uno llega por Instagram y se gana; otro por WhatsApp y se pierde
INSERT INTO crm.leads (id, tenant_id, full_name, whatsapp, email, channel, source_detail, customer_type_id, owner_employee_id, branch_id,
                       interest, expected_date, estimated_budget, guests_estimate) VALUES
 ('a6000000-0000-0000-0000-000000000301','aaaaaaaa-0000-0000-0000-000000000001','Ana López','+50255550101','ana@example.com','instagram',
  'Reel de barra móvil','a6000000-0000-0000-0000-000000000201','a5000000-0000-0000-0000-000000000f01','a0000000-0000-0000-0000-0000000000b1',
  'Barra de coctelería para boda','2026-12-19',60000,150),
 ('a6000000-0000-0000-0000-000000000302','aaaaaaaa-0000-0000-0000-000000000001','Carlos Pérez','+50255550202',NULL,'whatsapp',
  NULL,'a6000000-0000-0000-0000-000000000201','a5000000-0000-0000-0000-000000000f01','a0000000-0000-0000-0000-0000000000b1',
  'Boda','2027-02-14',40000,90);
DO $$ BEGIN
  PERFORM crm.convert_lead('a6000000-0000-0000-0000-000000000302');
  RAISE EXCEPTION 'FALLO: se convirtió un prospecto sin calificar';
EXCEPTION WHEN SQLSTATE 'CR001' THEN RAISE NOTICE 'OK solo un prospecto calificado se convierte en cliente';
END $$;
DO $$ BEGIN
  INSERT INTO crm.leads (tenant_id, full_name, channel) VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Sin contacto','web');
  RAISE EXCEPTION 'FALLO: prospecto sin forma de contacto';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un prospecto necesita correo, teléfono o WhatsApp';
END $$;
UPDATE crm.leads SET status = 'contacted' WHERE id = 'a6000000-0000-0000-0000-000000000301';
UPDATE crm.leads SET status = 'qualified' WHERE id IN ('a6000000-0000-0000-0000-000000000301','a6000000-0000-0000-0000-000000000302');
SELECT crm.convert_lead('a6000000-0000-0000-0000-000000000301', NULL, NULL, 'Boda López–Morales (barra premium)', 'novia') AS deal_boda \gset
SELECT crm.convert_lead('a6000000-0000-0000-0000-000000000302') AS deal_perdido \gset
SELECT converted_customer_id AS cliente_boda FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301' \gset
SELECT id AS contacto_novia FROM crm.customer_contacts WHERE customer_id = :'cliente_boda' AND is_primary \gset
INSERT INTO crm.customer_contacts (tenant_id, customer_id, full_name, contact_role, whatsapp) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001', :'cliente_boda', 'Sofía Rivas', 'wedding planner', '+50255550303');
DO $$ BEGIN
  INSERT INTO crm.customer_contacts (tenant_id, customer_id, full_name, is_primary)
  SELECT tenant_id, converted_customer_id, 'Otro principal', true FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301';
  RAISE EXCEPTION 'FALLO: dos contactos principales';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK un solo contacto principal por cliente';
END $$;
DO $$ BEGIN
  UPDATE crm.leads SET full_name = 'Cambio' WHERE id = 'a6000000-0000-0000-0000-000000000301';
  RAISE EXCEPTION 'FALLO: prospecto convertido editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK un prospecto convertido es historial';
END $$;
INSERT INTO crm.activities (tenant_id, deal_id, contact_id, activity_type, subject, status, completed_at, outcome) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001', :'deal_boda', :'contacto_novia', 'degustacion', 'Degustación de 6 cocteles de autor', 'done', now(), 'Eligen 3 cocteles'),
 ('aaaaaaaa-0000-0000-0000-000000000001', :'deal_boda', :'contacto_novia', 'visita_tecnica', 'Visita técnica a la finca', 'pending', NULL, NULL);

-- Avance por el embudo con fechas explícitas (días en etapa deterministas)
UPDATE crm.deals SET stage_id = 'a6000000-0000-0000-0000-000000000112', stage_entered_at = stage_entered_at + interval '3 days' WHERE id = :'deal_boda';
UPDATE crm.deals SET stage_id = 'a6000000-0000-0000-0000-000000000113', stage_entered_at = stage_entered_at + interval '5 days' WHERE id = :'deal_boda';
UPDATE crm.deals SET stage_id = 'a6000000-0000-0000-0000-000000000114', stage_entered_at = stage_entered_at + interval '2 days', guests_count = 160 WHERE id = :'deal_boda';
UPDATE crm.deals SET stage_id = 'a6000000-0000-0000-0000-000000000116', stage_entered_at = stage_entered_at + interval '1 day',
                     lost_reason = 'Eligió otro proveedor por precio' WHERE id = :'deal_perdido';
DO $$ BEGIN
  UPDATE crm.deals SET status = 'won' WHERE id = (SELECT converted_deal_id FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301');
  RAISE EXCEPTION 'FALLO: estado del negocio editado sin mover la etapa';
EXCEPTION WHEN SQLSTATE 'CR004' THEN RAISE NOTICE 'OK el estado del negocio sale de su etapa';
END $$;
DO $$ BEGIN
  UPDATE crm.deal_stage_history SET notes = 'x' WHERE deal_id = (SELECT converted_deal_id FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301');
  RAISE EXCEPTION 'FALLO: historial de etapas editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK el historial de etapas es inmutable';
END $$;
DO $$ DECLARE d crm.deals%ROWTYPE; c core.customers%ROWTYPE; BEGIN
  SELECT * INTO d FROM crm.deals WHERE id = (SELECT converted_deal_id FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301');
  SELECT * INTO c FROM core.customers WHERE id = d.customer_id;
  IF c.lifecycle_stage <> 'prospect' OR c.customer_type_id <> 'a6000000-0000-0000-0000-000000000201' OR c.source_lead_id <> 'a6000000-0000-0000-0000-000000000301'
     OR c.assigned_employee_id <> 'a5000000-0000-0000-0000-000000000f01' THEN RAISE EXCEPTION 'FALLO: cliente creado desde el prospecto %', c; END IF;
  IF d.status <> 'open' OR d.estimated_value <> 60000 OR d.service_date <> '2026-12-19' OR d.guests_count <> 160 THEN RAISE EXCEPTION 'FALLO: negocio %', d; END IF;
  IF (SELECT count(*) FROM crm.deal_stage_history WHERE deal_id = d.id) <> 4
     OR (SELECT string_agg(days_in_previous_stage::text, ',' ORDER BY changed_at) FROM crm.deal_stage_history WHERE deal_id = d.id AND from_stage_id IS NOT NULL) <> '3.00,5.00,2.00' THEN
    RAISE EXCEPTION 'FALLO: historial de etapas'; END IF;
  IF (SELECT status FROM crm.deals WHERE lost_reason IS NOT NULL AND lead_id = 'a6000000-0000-0000-0000-000000000302') <> 'lost' THEN
    RAISE EXCEPTION 'FALLO: negocio perdido'; END IF;
  RAISE NOTICE 'OK prospecto → cliente (prospect) + contacto principal + negocio; 3 cambios de etapa con 3, 5 y 2 días; negocio perdido con motivo';
END $$;

\echo '--- 35. CRM: cotización v1 → v2 con descuento aprobado → contrato:'
INSERT INTO crm.quotes (id, tenant_id, deal_id, valid_until, terms_and_conditions) VALUES
 ('a6000000-0000-0000-0000-000000000401','aaaaaaaa-0000-0000-0000-000000000001', :'deal_boda', CURRENT_DATE + 30, 'Anticipo 50 % para reservar la fecha');
INSERT INTO crm.quote_lines (tenant_id, quote_id, line_no, line_kind, description, quantity, unit, unit_price, unit_cost_estimate, is_optional) VALUES
 ('aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000401',1,'package','Barra libre premium 5 horas',150,'persona',300,120,false),
 ('aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000401',2,'service','Coctel de bienvenida',150,'persona',40,15,false),
 ('aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000401',3,'rental','Mobiliario lounge y barra iluminada',1,'evento',5000,2500,false),
 ('aaaaaaaa-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000401',4,'service','Hora extra de barra (opcional)',1,'hora',3500,1000,true);
UPDATE crm.quotes SET status = 'sent' WHERE id = 'a6000000-0000-0000-0000-000000000401';
DO $$ DECLARE q crm.quotes%ROWTYPE; BEGIN
  SELECT * INTO q FROM crm.quotes WHERE id = 'a6000000-0000-0000-0000-000000000401';
  IF q.version <> 1 OR q.subtotal <> 56000 OR q.total <> 56000 OR q.net_amount <> 50000 OR q.tax_amount <> 6000
     OR q.estimated_cost <> 22750 OR q.estimated_margin <> 27250 OR q.sent_at IS NULL THEN
    RAISE EXCEPTION 'FALLO: totales de la cotización v1 %', q; END IF;
  RAISE NOTICE 'OK cotización #% v1: Q56,000 con IVA incluido (neto 50,000, IVA 6,000), costo estimado 22,750; la línea opcional no suma', q.quote_number;
END $$;
DO $$ BEGIN
  UPDATE crm.quotes SET discount_amount = 1000 WHERE id = 'a6000000-0000-0000-0000-000000000401';
  RAISE EXCEPTION 'FALLO: cotización enviada editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK una cotización enviada no se edita: se versiona';
END $$;
DO $$ BEGIN
  UPDATE crm.quote_lines SET quantity = 200 WHERE quote_id = 'a6000000-0000-0000-0000-000000000401' AND line_no = 1;
  RAISE EXCEPTION 'FALLO: líneas de cotización enviada editables';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK las líneas de una cotización enviada no cambian';
END $$;
SELECT crm.new_quote_version('a6000000-0000-0000-0000-000000000401', CURRENT_DATE + 30) AS cotizacion_v2 \gset
UPDATE crm.quote_lines SET quantity = 160 WHERE quote_id = :'cotizacion_v2' AND line_no IN (1,2);
UPDATE crm.quote_lines SET unit_price = 8600 WHERE quote_id = :'cotizacion_v2' AND line_no = 3;
UPDATE crm.quotes SET discount_amount = 7000 WHERE id = :'cotizacion_v2';
DO $$ BEGIN
  UPDATE crm.quotes SET status = 'sent' WHERE deal_id = (SELECT converted_deal_id FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301') AND version = 2;
  RAISE EXCEPTION 'FALLO: descuento del 11 %% enviado sin aprobación';
EXCEPTION WHEN SQLSTATE 'CR002' THEN RAISE NOTICE 'OK un descuento mayor al máximo del tipo de cliente (10 %%) exige aprobación humana';
END $$;
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a6000000-0000-0000-0000-000000000c01','aaaaaaaa-0000-0000-0000-000000000001','crm_quote_discount','Descuento 11.11 % boda López','approved', now());
UPDATE crm.quotes SET status = 'sent', approval_request_id = 'a6000000-0000-0000-0000-000000000c01' WHERE id = :'cotizacion_v2';
UPDATE crm.quotes SET status = 'viewed' WHERE id = :'cotizacion_v2';
DO $$ BEGIN
  UPDATE crm.quotes SET status = 'accepted' WHERE id = 'a6000000-0000-0000-0000-000000000401';
  RAISE EXCEPTION 'FALLO: se aceptó una versión reemplazada';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK una versión reemplazada no se acepta';
END $$;
UPDATE crm.quotes SET status = 'accepted', accepted_by_contact_id = :'contacto_novia' WHERE id = :'cotizacion_v2';
DO $$ BEGIN
  PERFORM crm.create_sales_order('a6000000-0000-0000-0000-000000000401');
  RAISE EXCEPTION 'FALLO: contrato desde una cotización no aceptada';
EXCEPTION WHEN SQLSTATE 'CR006' THEN RAISE NOTICE 'OK el contrato nace de la cotización aceptada';
END $$;
SELECT crm.create_sales_order(:'cotizacion_v2', 'evento', 'a4000000-0000-0000-0000-000000000133', 'a6000000-0000-0000-0000-000000000b01') AS contrato_boda \gset
DO $$ DECLARE q1 crm.quotes%ROWTYPE; q2 crm.quotes%ROWTYPE; o crm.sales_orders%ROWTYPE; d crm.deals%ROWTYPE; BEGIN
  SELECT * INTO q1 FROM crm.quotes WHERE id = 'a6000000-0000-0000-0000-000000000401';
  SELECT * INTO q2 FROM crm.quotes WHERE deal_id = q1.deal_id AND version = 2;
  SELECT * INTO o FROM crm.sales_orders WHERE quote_id = q2.id;
  SELECT * INTO d FROM crm.deals WHERE id = q1.deal_id;
  IF q1.status <> 'superseded' OR q2.quote_number <> q1.quote_number OR q2.supersedes_quote_id <> q1.id OR q2.status <> 'accepted' THEN
    RAISE EXCEPTION 'FALLO: versionado de cotizaciones'; END IF;
  IF q2.subtotal <> 63000 OR q2.total <> 56000 OR q2.net_amount <> 50000 OR q2.estimated_cost <> 24100 OR q2.estimated_margin <> 25900 THEN
    RAISE EXCEPTION 'FALLO: totales v2 %', q2; END IF;
  IF o.total <> 56000 OR o.net_amount <> 50000 OR o.customer_id <> d.customer_id OR o.service_date <> '2026-12-19' OR o.status <> 'confirmed' OR o.signed_at IS NULL THEN
    RAISE EXCEPTION 'FALLO: contrato %', o; END IF;
  IF d.status <> 'won' OR d.stage_id <> 'a6000000-0000-0000-0000-000000000115' OR d.estimated_value <> 56000 OR d.won_at IS NULL THEN
    RAISE EXCEPTION 'FALLO: negocio ganado %', d; END IF;
  IF (SELECT lifecycle_stage FROM core.customers WHERE id = o.customer_id) <> 'active' THEN RAISE EXCEPTION 'FALLO: ciclo de vida del cliente'; END IF;
  RAISE NOTICE 'OK v1 reemplazada por v2 (160 invitados, descuento Q7,000 aprobado) aceptada → contrato Q56,000; negocio ganado y cliente activo';
END $$;
DO $$ BEGIN
  UPDATE crm.deals SET stage_id = 'a6000000-0000-0000-0000-000000000114' WHERE id = (SELECT converted_deal_id FROM crm.leads WHERE id = 'a6000000-0000-0000-0000-000000000301');
  RAISE EXCEPTION 'FALLO: negocio ganado regresó en el embudo';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK un negocio ganado no regresa en el embudo';
END $$;
DO $$ BEGIN
  UPDATE crm.sales_orders SET total = 50000 WHERE quote_id IS NOT NULL;
  RAISE EXCEPTION 'FALLO: monto del contrato editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK los montos del contrato vienen de la cotización aceptada';
END $$;

\echo '--- 36. CRM: plan de cobros, anticipo 50 % con FEL y póliza (pasivo):'
DO $$ BEGIN
  PERFORM crm.build_payment_schedule((SELECT id FROM crm.sales_orders WHERE order_number = 1),
            '[{"label":"Anticipo","kind":"anticipo","pct":50},{"label":"Saldo","kind":"saldo","pct":40}]');
  RAISE EXCEPTION 'FALLO: plan de cobros que no suma 100 %%';
EXCEPTION WHEN SQLSTATE 'CR006' THEN RAISE NOTICE 'OK el plan de cobros debe sumar el total del contrato';
END $$;
SELECT crm.build_payment_schedule(:'contrato_boda', jsonb_build_array(
         jsonb_build_object('label','Anticipo de reserva 50 %','kind','anticipo','pct',50,'due_date',CURRENT_DATE - 20),
         jsonb_build_object('label','Segundo pago 30 %','kind','abono','pct',30,'due_date',CURRENT_DATE - 5),
         jsonb_build_object('label','Saldo 20 %','kind','saldo','pct',20,'due_date',CURRENT_DATE + 15))) AS cuotas \gset
INSERT INTO fel.documents (id, tenant_id, direction, authorization_uuid, series, number, dte_type, issue_date, issuer_nit, receiver_nit,
                           net_amount, vat_amount, total, customer_id)
VALUES ('a6000000-0000-0000-0000-000000000501','aaaaaaaa-0000-0000-0000-000000000001','issued','66666666-0000-0000-0000-000000000501',
        'EV','501','FACT','2026-12-02','1234567K','CF',25000,3000,28000, :'cliente_boda');
INSERT INTO crm.customer_payments (id, tenant_id, sales_order_id, payment_kind, payment_date, amount, fel_document_id, reference) VALUES
 ('a6000000-0000-0000-0000-000000000601','aaaaaaaa-0000-0000-0000-000000000001', :'contrato_boda','anticipo','2026-12-02',28000,
  'a6000000-0000-0000-0000-000000000501','TRF-BI-0001');
DO $$ BEGIN
  INSERT INTO crm.customer_payments (tenant_id, sales_order_id, payment_kind, payment_date, amount, fel_document_id)
  SELECT 'aaaaaaaa-0000-0000-0000-000000000001', id, 'abono', '2026-12-02', 100, 'a1000000-0000-0000-0000-0000000000f2' FROM crm.sales_orders WHERE order_number = 1;
  RAISE EXCEPTION 'FALLO: cobro ligado a una factura recibida';
EXCEPTION WHEN SQLSTATE 'CR008' THEN RAISE NOTICE 'OK un cobro solo se liga a una factura FEL emitida y vigente';
END $$;
SELECT crm.record_customer_payment('a6000000-0000-0000-0000-000000000601', 'a2000000-0000-0000-0000-000000000001') AS txn_anticipo \gset
SELECT crm.post_customer_payment('a6000000-0000-0000-0000-000000000601', 'a1000000-0000-0000-0000-000000000017', 'a1000000-0000-0000-0000-000000000022') AS poliza_anticipo \gset
SELECT a.code, a.name, l.debit, l.credit FROM acct.journal_lines l JOIN fin.accounts a ON a.id = l.account_id
 WHERE l.journal_entry_id = :'poliza_anticipo' ORDER BY l.line_no;
SELECT acct.post_entry(:'poliza_anticipo') AS numero_poliza_anticipo \gset
DO $$ DECLARE p crm.customer_payments%ROWTYPE; t fin.transactions%ROWTYPE; s crm.payment_schedules%ROWTYPE; BEGIN
  SELECT * INTO p FROM crm.customer_payments WHERE id = 'a6000000-0000-0000-0000-000000000601';
  SELECT * INTO t FROM fin.transactions WHERE id = p.fin_transaction_id;
  SELECT * INTO s FROM crm.payment_schedules WHERE id = p.payment_schedule_id;
  IF p.status <> 'confirmed' OR p.vat_amount <> 3000 OR p.net_amount <> 25000 OR p.revenue_treatment <> 'advance_liability' THEN
    RAISE EXCEPTION 'FALLO: cobro %', p; END IF;
  IF t.amount_gtq <> 28000 OR t.account_id <> 'a6000000-0000-0000-0000-000000000b01' OR t.fel_document_id <> 'a6000000-0000-0000-0000-000000000501' OR t.customer_id <> p.customer_id THEN
    RAISE EXCEPTION 'FALLO: transacción del anticipo %', t; END IF;
  IF s.installment_no <> 1 OR s.amount <> 28000 OR s.amount_paid <> 28000 OR s.status <> 'paid'
     OR (SELECT balance FROM fin.receivables WHERE id = s.receivable_id) <> 0 OR (SELECT status FROM fin.receivables WHERE id = s.receivable_id) <> 'paid' THEN
    RAISE EXCEPTION 'FALLO: cuota del anticipo y su CxC'; END IF;
  IF (SELECT count(*) FROM fin.receivables WHERE customer_id = p.customer_id) <> 3 THEN RAISE EXCEPTION 'FALLO: 3 CxC del plan'; END IF;
  IF (SELECT status FROM acct.journal_entries WHERE id = p.journal_entry_id) <> 'posted'
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = p.journal_entry_id AND account_id = 'a6000000-0000-0000-0000-000000000b01') <> 25000
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = p.journal_entry_id AND account_id = 'a1000000-0000-0000-0000-000000000022') <> 3000
     OR (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = p.journal_entry_id AND account_id = 'a1000000-0000-0000-0000-000000000017') <> 28000
     OR (SELECT fel_document_id FROM acct.journal_entries WHERE id = p.journal_entry_id) <> 'a6000000-0000-0000-0000-000000000501' THEN
    RAISE EXCEPTION 'FALLO: póliza del anticipo'; END IF;
  IF crm.post_customer_payment(p.id, 'a1000000-0000-0000-0000-000000000017', 'a1000000-0000-0000-0000-000000000022') <> p.journal_entry_id THEN
    RAISE EXCEPTION 'FALLO: póliza duplicada'; END IF;
  RAISE NOTICE 'OK anticipo Q28,000 con FEL: bancos 28,000 / anticipos de clientes (pasivo) 25,000 + IVA débito 3,000; cuota 1 y su CxC pagadas; idempotente';
END $$;
INSERT INTO crm.customer_payments (id, tenant_id, sales_order_id, payment_kind, payment_date, amount) VALUES
 ('a6000000-0000-0000-0000-000000000602','aaaaaaaa-0000-0000-0000-000000000001', :'contrato_boda','abono','2026-12-03',30000);
DO $$ BEGIN
  PERFORM crm.record_customer_payment('a6000000-0000-0000-0000-000000000602', 'a2000000-0000-0000-0000-000000000001');
  RAISE EXCEPTION 'FALLO: cobro mayor al saldo';
EXCEPTION WHEN SQLSTATE 'CR007' THEN RAISE NOTICE 'OK un cobro no excede el saldo del contrato (y no deja transacción huérfana)';
END $$;
DELETE FROM crm.customer_payments WHERE id = 'a6000000-0000-0000-0000-000000000602';
DO $$ BEGIN
  UPDATE crm.customer_payments SET amount = 1000 WHERE id = 'a6000000-0000-0000-0000-000000000601';
  RAISE EXCEPTION 'FALLO: cobro confirmado editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK un cobro confirmado no cambia de monto';
END $$;
DO $$ BEGIN
  UPDATE crm.sales_orders SET status = 'cancelled', cancel_reason = 'Prueba' WHERE order_number = 1;
  RAISE EXCEPTION 'FALLO: contrato con cobros cancelado';
EXCEPTION WHEN SQLSTATE 'CR006' THEN RAISE NOTICE 'OK un contrato con dinero cobrado no se cancela sin reembolso';
END $$;
DO $$ BEGIN
  INSERT INTO crm.customer_payments (tenant_id, sales_order_id, payment_kind, payment_date, amount, status, fin_transaction_id)
  SELECT 'aaaaaaaa-0000-0000-0000-000000000001', id, 'reembolso', '2026-12-03', 500, 'confirmed', (SELECT fin_transaction_id FROM crm.customer_payments WHERE id = 'a6000000-0000-0000-0000-000000000601')
    FROM crm.sales_orders WHERE order_number = 1;
  RAISE EXCEPTION 'FALLO: reembolso sin aprobación';
EXCEPTION WHEN check_violation OR SQLSTATE 'CR002' THEN RAISE NOTICE 'OK un reembolso exige aprobación humana';
END $$;

\echo '--- 37. CRM: evento (1:1 con pos.events), personal con viáticos y costos directos:'
INSERT INTO core.suppliers (id, tenant_id, name, nit) VALUES
 ('a6000000-0000-0000-0000-000000000901','aaaaaaaa-0000-0000-0000-000000000001','Montajes Express','5544332');
SELECT crm.create_engagement(:'contrato_boda', 'a5000000-0000-0000-0000-000000000f01', NULL) AS evento_boda \gset
UPDATE crm.engagements SET coordinator_contact_id = (SELECT id FROM crm.customer_contacts WHERE contact_role = 'wedding planner'),
                           venue = 'Finca El Encanto, Antigua', start_at = '2026-12-19 18:00-06', end_at = '2026-12-19 23:00-06'
 WHERE id = :'evento_boda';
DO $$ DECLARE e crm.engagements%ROWTYPE; ev pos.events%ROWTYPE; BEGIN
  SELECT * INTO e FROM crm.engagements WHERE sales_order_id = (SELECT id FROM crm.sales_orders WHERE order_number = 1);
  SELECT * INTO ev FROM pos.events WHERE id = e.event_id;
  IF ev.id IS NULL OR ev.final_price <> 56000 OR ev.deposit_amount <> 28000 OR ev.deposit_paid_on <> '2026-12-02' OR ev.status <> 'deposit_paid'
     OR ev.event_date <> '2026-12-19' OR ev.customer_id <> e.customer_id OR ev.guests_count <> 160 THEN
    RAISE EXCEPTION 'FALLO: evento POS sincronizado %', ev; END IF;
  IF (SELECT event_id FROM crm.sales_orders WHERE id = e.sales_order_id) <> ev.id
     OR (SELECT count(*) FROM fin.receivables WHERE event_id = ev.id) <> 3 THEN RAISE EXCEPTION 'FALLO: enlaces al evento'; END IF;
  IF e.budget_revenue <> 50000 OR e.budget_cost <> 24100 OR e.status <> 'confirmed' THEN RAISE EXCEPTION 'FALLO: presupuesto del evento %', e; END IF;
  RAISE NOTICE 'OK evento CRM ↔ pos.events: precio 56,000, anticipo 28,000 (deposit_paid); contrato y 3 CxC ligados al evento';
END $$;
DO $$ BEGIN
  PERFORM crm.create_engagement((SELECT id FROM crm.sales_orders WHERE order_number = 1));
  RAISE EXCEPTION 'FALLO: dos eventos para un contrato';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK un contrato tiene un solo evento o proyecto';
END $$;

-- Personal: 2 bartenders internos (efectivo), montaje freelance (transferencia) y coordinador por planilla
INSERT INTO crm.engagement_staff (id, tenant_id, engagement_id, employee_id, supplier_id, staff_role, rate_type, agreed_rate, units, tip_amount,
                                  viaticos_transport, viaticos_food, payout_method) VALUES
 ('a6000000-0000-0000-0000-000000000701','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','a5000000-0000-0000-0000-000000000f02',NULL,'bartender','por_hora',50,8,100,50,75,'efectivo'),
 ('a6000000-0000-0000-0000-000000000702','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','a5000000-0000-0000-0000-000000000f03',NULL,'bartender','por_evento',450,1,0,0,75,'efectivo'),
 ('a6000000-0000-0000-0000-000000000703','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda',NULL,'a6000000-0000-0000-0000-000000000901','montaje','por_evento',1200,1,0,150,0,'transferencia'),
 ('a6000000-0000-0000-0000-000000000704','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','a5000000-0000-0000-0000-000000000f06',NULL,'coordinador','por_evento',300,1,0,0,0,'planilla');
DO $$ BEGIN
  INSERT INTO crm.engagement_staff (tenant_id, engagement_id, employee_id, supplier_id, staff_role, agreed_rate)
  SELECT tenant_id, id, 'a5000000-0000-0000-0000-000000000f04', 'a6000000-0000-0000-0000-000000000901', 'mesero', 100 FROM crm.engagements LIMIT 1;
  RAISE EXCEPTION 'FALLO: asignación con colaborador y proveedor a la vez';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK cada asignación es de un colaborador o de un proveedor/freelance';
END $$;
DO $$ BEGIN
  INSERT INTO crm.engagement_staff (tenant_id, engagement_id, employee_id, staff_role, agreed_rate, payment_status)
  SELECT tenant_id, id, 'a5000000-0000-0000-0000-000000000f04', 'mesero', 100, 'approved' FROM crm.engagements LIMIT 1;
  RAISE EXCEPTION 'FALLO: asignación creada aprobada';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK una asignación nace pendiente de aprobación';
END $$;
DO $$ BEGIN
  UPDATE crm.engagement_staff SET payment_status = 'approved' WHERE id = 'a6000000-0000-0000-0000-000000000701';
  RAISE EXCEPTION 'FALLO: pago a personal aprobado sin aprobación humana';
EXCEPTION WHEN SQLSTATE 'CR002' THEN RAISE NOTICE 'OK el pago a personal exige aprobación humana (crm_staff_payout)';
END $$;
INSERT INTO platform.approval_requests (id, tenant_id, action_type, summary, status, responded_at) VALUES
 ('a6000000-0000-0000-0000-000000000c02','aaaaaaaa-0000-0000-0000-000000000001','crm_staff_payout','Personal boda López 19-dic','approved', now());
UPDATE crm.engagement_staff SET payment_status = 'approved', approval_request_id = 'a6000000-0000-0000-0000-000000000c02' WHERE engagement_id = :'evento_boda';
DO $$ BEGIN
  UPDATE crm.engagement_staff SET viaticos_food = 500 WHERE id = 'a6000000-0000-0000-0000-000000000701';
  RAISE EXCEPTION 'FALLO: monto aprobado editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK los montos de una asignación aprobada no cambian';
END $$;
DO $$ BEGIN
  PERFORM crm.pay_staff_assignment('a6000000-0000-0000-0000-000000000704', 'a2000000-0000-0000-0000-000000000003');
  RAISE EXCEPTION 'FALLO: pago en efectivo de una asignación por planilla';
EXCEPTION WHEN SQLSTATE 'CR010' THEN RAISE NOTICE 'OK una asignación por planilla no se paga en efectivo';
END $$;
SELECT crm.pay_staff_assignment('a6000000-0000-0000-0000-000000000701', 'a2000000-0000-0000-0000-000000000003', 'a6000000-0000-0000-0000-000000000b02', '2026-12-19') AS pago_hugo \gset
SELECT crm.pay_staff_assignment('a6000000-0000-0000-0000-000000000702', 'a2000000-0000-0000-0000-000000000003', 'a6000000-0000-0000-0000-000000000b02', '2026-12-19') AS pago_ivan \gset
SELECT crm.pay_staff_assignment('a6000000-0000-0000-0000-000000000703', 'a2000000-0000-0000-0000-000000000001', 'a6000000-0000-0000-0000-000000000b02', '2026-12-20') AS pago_montaje \gset
UPDATE crm.engagement_staff SET payment_status = 'paid', payroll_run_id = 'a5000000-0000-0000-0000-000000000901' WHERE id = 'a6000000-0000-0000-0000-000000000704';
SELECT crm.post_staff_payout('a6000000-0000-0000-0000-000000000701', 'a6000000-0000-0000-0000-000000000b02', 'a6000000-0000-0000-0000-000000000b03', 'a1000000-0000-0000-0000-000000000011') AS poliza_hugo \gset
SELECT crm.post_staff_payout('a6000000-0000-0000-0000-000000000702', 'a6000000-0000-0000-0000-000000000b02', 'a6000000-0000-0000-0000-000000000b03', 'a1000000-0000-0000-0000-000000000011') AS poliza_ivan \gset
SELECT crm.post_staff_payout('a6000000-0000-0000-0000-000000000703', 'a6000000-0000-0000-0000-000000000b02', 'a6000000-0000-0000-0000-000000000b03', 'a1000000-0000-0000-0000-000000000017') AS poliza_montaje \gset
SELECT acct.post_entry(:'poliza_hugo') AS n1, acct.post_entry(:'poliza_ivan') AS n2, acct.post_entry(:'poliza_montaje') AS n3 \gset
DO $$ BEGIN
  PERFORM crm.post_staff_payout('a6000000-0000-0000-0000-000000000704', 'a6000000-0000-0000-0000-000000000b02', NULL, 'a1000000-0000-0000-0000-000000000011');
  RAISE EXCEPTION 'FALLO: póliza aparte para pago por planilla';
EXCEPTION WHEN SQLSTATE 'CR009' THEN RAISE NOTICE 'OK el pago por planilla se contabiliza en la póliza de planilla';
END $$;
DO $$ DECLARE s crm.engagement_staff%ROWTYPE; BEGIN
  SELECT * INTO s FROM crm.engagement_staff WHERE id = 'a6000000-0000-0000-0000-000000000701';
  IF s.base_amount <> 400 OR s.labor_amount <> 500 OR s.viaticos_total <> 125 OR s.total_amount <> 625 OR s.payment_status <> 'paid' THEN
    RAISE EXCEPTION 'FALLO: cálculo de la asignación %', s; END IF;
  IF (SELECT amount_gtq FROM fin.transactions WHERE id = s.fin_transaction_id) <> -625
     OR (SELECT employee_id FROM fin.transactions WHERE id = s.fin_transaction_id) <> s.employee_id THEN RAISE EXCEPTION 'FALLO: salida de caja'; END IF;
  IF (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = s.journal_entry_id AND account_id = 'a6000000-0000-0000-0000-000000000b02') <> 500
     OR (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = s.journal_entry_id AND account_id = 'a6000000-0000-0000-0000-000000000b03') <> 125
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = s.journal_entry_id AND account_id = 'a1000000-0000-0000-0000-000000000011') <> 625
     OR (SELECT status FROM acct.journal_entries WHERE id = s.journal_entry_id) <> 'posted' THEN RAISE EXCEPTION 'FALLO: póliza del pago a personal'; END IF;
  IF (SELECT count(*) FROM acct.journal_lines WHERE journal_entry_id = (SELECT journal_entry_id FROM crm.engagement_staff WHERE id = 'a6000000-0000-0000-0000-000000000702')) <> 3
     OR (SELECT count(*) FROM acct.journal_lines WHERE journal_entry_id = (SELECT journal_entry_id FROM crm.engagement_staff WHERE id = 'a6000000-0000-0000-0000-000000000703')) <> 3 THEN
    RAISE EXCEPTION 'FALLO: pólizas de Ivan y montaje'; END IF;
  RAISE NOTICE 'OK personal: Hugo 8 h × Q50 + propina 100 + viáticos 125 = Q625 (mano de obra 500 / viáticos 125 / caja 625); montaje freelance por transferencia; coordinador por planilla';
END $$;
DO $$ BEGIN
  UPDATE crm.engagement_staff SET tip_amount = 0 WHERE id = 'a6000000-0000-0000-0000-000000000701';
  RAISE EXCEPTION 'FALLO: asignación pagada editable';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK una asignación pagada es historial';
END $$;

-- Costos directos: insumos desde inventario, alquiler con FEL recibida, viático por caja chica, transporte en borrador
INSERT INTO inv.movements (id, tenant_id, location_id, product_id, movement_type, quantity, unit_cost, subtotal, occurred_at, business_date, notes)
SELECT 'a6000000-0000-0000-0000-000000000911','aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000003a1', id,
       'other', -10, 280, -2800, '2026-12-19 15:00-06', '2026-12-19', 'Salida a evento boda López'
  FROM inv.products WHERE name = 'Tequila 1';
INSERT INTO fel.documents (id, tenant_id, direction, authorization_uuid, series, number, dte_type, issue_date, issuer_nit, receiver_nit,
                           net_amount, vat_amount, total, supplier_id)
VALUES ('a6000000-0000-0000-0000-000000000502','aaaaaaaa-0000-0000-0000-000000000001','received','66666666-0000-0000-0000-000000000502',
        'ME','77','FACT','2026-12-18','5544332','1234567K',2000,240,2240,'a6000000-0000-0000-0000-000000000901');
INSERT INTO fin.transactions (id, tenant_id, money_account_id, txn_date, amount, amount_gtq, account_id, supplier_id, description, fel_document_id) VALUES
 ('a6000000-0000-0000-0000-000000000921','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000001','2026-12-18',-2240,-2240,
  'a6000000-0000-0000-0000-000000000b04','a6000000-0000-0000-0000-000000000901','Alquiler de cristalería boda López','a6000000-0000-0000-0000-000000000502');
INSERT INTO fin.petty_cash_vouchers (id, tenant_id, fund_id, voucher_date, amount, account_id, description, beneficiary_name) VALUES
 ('a6000000-0000-0000-0000-000000000931','aaaaaaaa-0000-0000-0000-000000000001','a2000000-0000-0000-0000-0000000000f1','2026-12-19',120,
  'a6000000-0000-0000-0000-000000000b03','Gasolina traslado de barra a Antigua','Gasolinera');
INSERT INTO crm.engagement_expenses (id, tenant_id, engagement_id, expense_kind, source_kind, description, expense_date, amount, vat_amount,
                                     account_id, status, fel_document_id, fin_transaction_id, petty_cash_voucher_id, inv_movement_id, is_billable_to_customer) VALUES
 ('a6000000-0000-0000-0000-000000000801','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','insumos','inventario','10 botellas de tequila','2026-12-19',NULL,0,
  'a4000000-0000-0000-0000-000000000142','approved',NULL,NULL,NULL,'a6000000-0000-0000-0000-000000000911',false),
 ('a6000000-0000-0000-0000-000000000802','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','alquiler','compra_directa','Cristalería y hieleras','2026-12-18',2240,240,
  'a6000000-0000-0000-0000-000000000b04','paid','a6000000-0000-0000-0000-000000000502','a6000000-0000-0000-0000-000000000921',NULL,NULL,false),
 ('a6000000-0000-0000-0000-000000000803','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','viaticos','caja_chica','Gasolina traslado','2026-12-19',NULL,0,
  NULL,'approved',NULL,NULL,'a6000000-0000-0000-0000-000000000931',NULL,false),
 ('a6000000-0000-0000-0000-000000000804','aaaaaaaa-0000-0000-0000-000000000001', :'evento_boda','transporte','compra_directa','Flete de mobiliario (pendiente)','2026-12-19',600,0,
  'a6000000-0000-0000-0000-000000000b04','draft',NULL,NULL,NULL,NULL,true);
DO $$ BEGIN
  INSERT INTO crm.engagement_expenses (tenant_id, engagement_id, expense_kind, description, expense_date, amount, vat_amount, fel_document_id)
  SELECT tenant_id, id, 'insumos', 'Con factura emitida', '2026-12-19', 560, 60, 'a1000000-0000-0000-0000-0000000000f2' FROM crm.engagements LIMIT 0;
  INSERT INTO crm.engagement_expenses (tenant_id, engagement_id, expense_kind, description, expense_date, amount, vat_amount, fel_document_id)
  SELECT tenant_id, id, 'insumos', 'Con factura emitida', '2026-12-19', 28000, 3000, 'a6000000-0000-0000-0000-000000000501' FROM crm.engagements LIMIT 1;
  RAISE EXCEPTION 'FALLO: costo ligado a una factura emitida';
EXCEPTION WHEN SQLSTATE 'CR011' THEN RAISE NOTICE 'OK un costo solo se liga a una factura FEL recibida';
END $$;
DO $$ BEGIN
  INSERT INTO inv.movements (id, tenant_id, location_id, product_id, movement_type, quantity, unit_cost, subtotal, occurred_at, business_date)
  SELECT 'a6000000-0000-0000-0000-000000000912', tenant_id, location_id, product_id, 'purchase', 5, 280, 1400, occurred_at, business_date
    FROM inv.movements WHERE id = 'a6000000-0000-0000-0000-000000000911';
  INSERT INTO crm.engagement_expenses (tenant_id, engagement_id, expense_kind, source_kind, description, expense_date, amount, inv_movement_id)
  SELECT e.tenant_id, e.id, 'insumos', 'inventario', 'Entrada, no salida', '2026-12-19', NULL, 'a6000000-0000-0000-0000-000000000912'
    FROM crm.engagements e LIMIT 1;
  RAISE EXCEPTION 'FALLO: costo de inventario con una entrada';
EXCEPTION WHEN SQLSTATE 'CR011' THEN RAISE NOTICE 'OK el costo de inventario se liga a una salida';
END $$;
DO $$ BEGIN
  INSERT INTO crm.engagement_expenses (tenant_id, engagement_id, expense_kind, source_kind, description, expense_date, amount, petty_cash_voucher_id)
  SELECT tenant_id, id, 'viaticos', 'caja_chica', 'Monto distinto al vale', '2026-12-19', 999, 'a6000000-0000-0000-0000-000000000931' FROM crm.engagements LIMIT 1;
  RAISE EXCEPTION 'FALLO: costo distinto del vale de caja chica';
EXCEPTION WHEN SQLSTATE 'CR011' THEN RAISE NOTICE 'OK el costo por caja chica coincide con su vale';
END $$;
SELECT crm.post_engagement_expense('a6000000-0000-0000-0000-000000000801', 'a4000000-0000-0000-0000-000000000101') AS poliza_insumos \gset
SELECT crm.post_engagement_expense('a6000000-0000-0000-0000-000000000802', 'a1000000-0000-0000-0000-000000000017', 'a1000000-0000-0000-0000-000000000013') AS poliza_alquiler \gset
SELECT acct.post_entry(:'poliza_insumos') AS n4, acct.post_entry(:'poliza_alquiler') AS n5 \gset
DO $$ DECLARE x crm.engagement_expenses%ROWTYPE; BEGIN
  SELECT * INTO x FROM crm.engagement_expenses WHERE id = 'a6000000-0000-0000-0000-000000000801';
  IF x.amount <> 2800 OR x.net_amount <> 2800 THEN RAISE EXCEPTION 'FALLO: costo desde inventario %', x; END IF;
  SELECT * INTO x FROM crm.engagement_expenses WHERE id = 'a6000000-0000-0000-0000-000000000803';
  IF x.amount <> 120 OR x.account_id <> 'a6000000-0000-0000-0000-000000000b03' THEN RAISE EXCEPTION 'FALLO: costo desde caja chica %', x; END IF;
  SELECT * INTO x FROM crm.engagement_expenses WHERE id = 'a6000000-0000-0000-0000-000000000802';
  IF x.supplier_id <> 'a6000000-0000-0000-0000-000000000901' OR x.net_amount <> 2000
     OR (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = x.journal_entry_id AND account_id = 'a6000000-0000-0000-0000-000000000b04') <> 2000
     OR (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = x.journal_entry_id AND account_id = 'a1000000-0000-0000-0000-000000000013') <> 240
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = x.journal_entry_id AND account_id = 'a1000000-0000-0000-0000-000000000017') <> 2240 THEN
    RAISE EXCEPTION 'FALLO: póliza del alquiler'; END IF;
  IF (SELECT staff_cost FROM pos.events WHERE id = (SELECT event_id FROM crm.engagements WHERE id = x.engagement_id)) <> 2800
     OR (SELECT other_costs FROM pos.events WHERE id = (SELECT event_id FROM crm.engagements WHERE id = x.engagement_id)) <> 5520 THEN
    RAISE EXCEPTION 'FALLO: costos sincronizados al evento POS'; END IF;
  RAISE NOTICE 'OK costos: tequila desde kardex Q2,800, alquiler con FEL (2,000 + IVA crédito 240), gasolina por caja chica Q120; evento POS con costo de personal 2,800';
END $$;

\echo '--- 38. CRM: ejecución, cierre, reconocimiento del ingreso y saldo:'
UPDATE crm.engagements SET status = 'in_progress' WHERE id = :'evento_boda';
UPDATE crm.engagements SET status = 'completed' WHERE id = :'evento_boda';
DO $$ BEGIN
  UPDATE crm.engagements SET status = 'closed' WHERE id = (SELECT id FROM crm.engagements LIMIT 1);
  RAISE EXCEPTION 'FALLO: evento cerrado con costos en borrador';
EXCEPTION WHEN SQLSTATE 'CR012' THEN RAISE NOTICE 'OK no se cierra un evento con costos en borrador o pagos pendientes';
END $$;
UPDATE crm.engagement_expenses SET status = 'cancelled' WHERE id = 'a6000000-0000-0000-0000-000000000804';
DO $$ BEGIN
  PERFORM crm.recognize_revenue((SELECT id FROM crm.sales_orders WHERE order_number = 1), '2026-12-18');
  RAISE EXCEPTION 'FALLO: ingreso reconocido antes del servicio';
EXCEPTION WHEN SQLSTATE 'CR009' THEN RAISE NOTICE 'OK el ingreso se reconoce cuando el servicio ya se prestó';
END $$;
DO $$ BEGIN
  IF (SELECT advances_liability_gtq FROM analytics.v_crm_receivables_and_advances WHERE order_number = 1) <> 25000 THEN
    RAISE EXCEPTION 'FALLO: anticipo en pasivo antes de reconocer'; END IF;
  RAISE NOTICE 'OK antes del reconocimiento: Q25,000 de anticipo neto en pasivo';
END $$;
SELECT crm.recognize_revenue(:'contrato_boda', '2026-12-20') AS poliza_ingreso \gset
SELECT acct.post_entry(:'poliza_ingreso') AS n6 \gset
INSERT INTO crm.customer_payments (id, tenant_id, sales_order_id, payment_schedule_id, payment_kind, payment_date, amount) VALUES
 ('a6000000-0000-0000-0000-000000000603','aaaaaaaa-0000-0000-0000-000000000001', :'contrato_boda',
  (SELECT id FROM crm.payment_schedules WHERE sales_order_id = :'contrato_boda' AND installment_no = 3), 'saldo','2026-12-21',11200);
SELECT crm.record_customer_payment('a6000000-0000-0000-0000-000000000603', 'a2000000-0000-0000-0000-000000000001') AS txn_saldo \gset
SELECT crm.post_customer_payment('a6000000-0000-0000-0000-000000000603', 'a1000000-0000-0000-0000-000000000017') AS poliza_saldo \gset
SELECT acct.post_entry(:'poliza_saldo') AS n7 \gset
UPDATE crm.engagements SET status = 'closed' WHERE id = :'evento_boda';
DO $$ DECLARE o crm.sales_orders%ROWTYPE; e crm.engagements%ROWTYPE; p crm.customer_payments%ROWTYPE; ev pos.events%ROWTYPE; BEGIN
  SELECT * INTO o FROM crm.sales_orders WHERE order_number = 1;
  SELECT * INTO e FROM crm.engagements WHERE sales_order_id = o.id;
  SELECT * INTO p FROM crm.customer_payments WHERE id = 'a6000000-0000-0000-0000-000000000603';
  SELECT * INTO ev FROM pos.events WHERE id = e.event_id;
  IF e.status <> 'closed' OR e.completed_at IS NULL OR e.closed_at IS NULL OR o.status <> 'closed' THEN RAISE EXCEPTION 'FALLO: cierre % / %', e.status, o.status; END IF;
  IF o.revenue_recognized_at <> '2026-12-20'
     OR (SELECT debit FROM acct.journal_lines WHERE journal_entry_id = o.revenue_entry_id AND account_id = 'a6000000-0000-0000-0000-000000000b01') <> 25000
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = o.revenue_entry_id AND account_id = 'a4000000-0000-0000-0000-000000000133') <> 25000 THEN
    RAISE EXCEPTION 'FALLO: póliza de reconocimiento del ingreso'; END IF;
  IF p.revenue_treatment <> 'direct_revenue' OR p.payment_schedule_id IS NULL
     OR (SELECT credit FROM acct.journal_lines WHERE journal_entry_id = p.journal_entry_id AND account_id = 'a4000000-0000-0000-0000-000000000133') <> 11200 THEN
    RAISE EXCEPTION 'FALLO: saldo cobrado después del evento %', p; END IF;
  IF (SELECT coalesce(sum(l.credit - l.debit), 0) FROM acct.journal_lines l JOIN acct.journal_entries j ON j.id = l.journal_entry_id
       WHERE l.account_id = 'a6000000-0000-0000-0000-000000000b01' AND j.status = 'posted') <> 0 THEN
    RAISE EXCEPTION 'FALLO: la cuenta de anticipos debe quedar en cero'; END IF;
  IF ev.final_payment_amount <> 11200 OR ev.final_paid_on <> '2026-12-21' OR ev.status <> 'deposit_paid' THEN RAISE EXCEPTION 'FALLO: evento POS tras el saldo %', ev; END IF;
  RAISE NOTICE 'OK evento completado → contrato entregado; ingreso reconocido (anticipos 25,000 → ingreso); saldo 11,200 directo a ingreso; anticipos en cero; evento cerrado';
END $$;
DO $$ BEGIN
  INSERT INTO crm.engagement_expenses (tenant_id, engagement_id, expense_kind, description, expense_date, amount)
  SELECT tenant_id, id, 'otro', 'Tardío', '2026-12-22', 50 FROM crm.engagements LIMIT 1;
  RAISE EXCEPTION 'FALLO: costo en evento cerrado';
EXCEPTION WHEN SQLSTATE 'CR003' THEN RAISE NOTICE 'OK un evento cerrado no recibe costos';
END $$;
DO $$ BEGIN
  PERFORM crm.recognize_revenue((SELECT id FROM crm.sales_orders WHERE order_number = 1), '2026-12-21');
  IF (SELECT count(*) FROM acct.journal_entries WHERE source_table = 'crm.sales_orders') <> 1 THEN RAISE EXCEPTION 'FALLO: reconocimiento duplicado'; END IF;
  RAISE NOTICE 'OK el reconocimiento del ingreso es idempotente';
END $$;

\echo '--- 39. Embudo comercial por etapa:'
SELECT stage_name, stage_kind, open_deals, deals_entered, deals_won_after, conversion_to_won_pct, avg_days_in_stage, pipeline_win_rate_pct
  FROM analytics.v_crm_pipeline_summary WHERE pipeline_code = 'bodas' ORDER BY sort_order;
\echo '--- 40. Cobros y anticipos por contrato:'
SELECT order_number, title, contracted_gtq, collected_gtq, balance_gtq, advances_liability_gtq, fel_invoiced_gtq, collected_pending_fel_gtq,
       overdue_installments, overdue_amount, revenue_recognized FROM analytics.v_crm_receivables_and_advances;
\echo '--- 41. Rentabilidad del evento:'
SELECT name, net_revenue_gtq, cost_insumos, cost_staff_labor, cost_viaticos, cost_alquiler, total_cost, gross_margin, gross_margin_pct,
       budget_cost, cost_vs_budget, quoted_margin_gtq FROM analytics.v_crm_engagement_profitability;
DO $$ DECLARE s1 record; s4 record; r record; pr record; BEGIN
  SELECT * INTO s1 FROM analytics.v_crm_pipeline_summary WHERE stage_code = 'nuevo';
  SELECT * INTO s4 FROM analytics.v_crm_pipeline_summary WHERE stage_code = 'negociacion';
  IF s1.deals_entered <> 2 OR s1.deals_won_after <> 1 OR s1.conversion_to_won_pct <> 50 OR s1.avg_days_in_stage <> 2 OR s1.pipeline_win_rate_pct <> 50
     OR s4.deals_entered <> 1 OR s4.conversion_to_won_pct <> 100 OR s1.open_deals <> 0 THEN
    RAISE EXCEPTION 'FALLO: embudo % / %', s1, s4; END IF;
  SELECT * INTO r FROM analytics.v_crm_receivables_and_advances WHERE order_number = 1;
  IF r.contracted_gtq <> 56000 OR r.collected_gtq <> 39200 OR r.balance_gtq <> 16800 OR r.advances_liability_gtq <> 0
     OR r.fel_invoiced_gtq <> 28000 OR r.collected_pending_fel_gtq <> 11200 OR r.overdue_installments <> 1 OR r.overdue_amount <> 16800
     OR r.next_due_date <> CURRENT_DATE - 5 OR NOT r.revenue_recognized OR r.payments_without_entry <> 0 THEN
    RAISE EXCEPTION 'FALLO: cobros y anticipos %', r; END IF;
  SELECT * INTO pr FROM analytics.v_crm_engagement_profitability WHERE order_number = 1;
  IF pr.net_revenue_gtq <> 50000 OR pr.cost_insumos <> 2800 OR pr.cost_insumos_inventory <> 2800 OR pr.cost_staff_labor <> 2450 OR pr.cost_viaticos <> 470
     OR pr.cost_alquiler <> 2000 OR pr.cost_transporte <> 0 OR pr.total_cost <> 7720 OR pr.gross_margin <> 42280 OR pr.gross_margin_pct <> 84.6
     OR pr.cost_vs_budget <> -16380 OR pr.quoted_margin_gtq <> 25900 OR pr.staff_count <> 4 OR pr.billable_expenses <> 0 OR pr.collected_gtq <> 39200 THEN
    RAISE EXCEPTION 'FALLO: rentabilidad %', pr; END IF;
  RAISE NOTICE 'OK vistas CRM: conversión 50 %% desde contacto inicial, 2 días promedio; saldo 16,800 vencido; margen bruto Q42,280 (84.6 %%) contra 25,900 cotizado';
END $$;

-- Aislamiento por módulo: el CRM comercial no expone dinero ni planilla
SELECT set_config('app.modules','crm',false) \gset
DO $$ DECLARE n int; BEGIN
  IF (SELECT count(*) FROM crm.leads) = 0 OR (SELECT count(*) FROM crm.quotes) = 0 OR (SELECT count(*) FROM crm.deals) = 0
     OR (SELECT count(*) FROM analytics.v_crm_pipeline_summary) = 0 OR (SELECT count(*) FROM crm.engagements) = 0 THEN
    RAISE EXCEPTION 'FALLO: el módulo crm no ve su embudo'; END IF;
  SELECT (SELECT count(*) FROM crm.customer_payments) + (SELECT count(*) FROM crm.payment_schedules) + (SELECT count(*) FROM crm.engagement_staff)
       + (SELECT count(*) FROM crm.engagement_expenses) + (SELECT count(*) FROM analytics.v_crm_receivables_and_advances)
       + (SELECT count(*) FROM analytics.v_crm_engagement_profitability) + (SELECT count(*) FROM fin.receivables) + (SELECT count(*) FROM hr.employees) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: con solo crm se ven % filas de dinero o personas', n; END IF;
  RAISE NOTICE 'OK con solo el módulo crm: prospectos, negocios, cotizaciones y eventos sí; cobros, personal, costos y sus vistas no';
END $$;
SELECT set_config('app.modules','fin',false) \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM crm.leads) + (SELECT count(*) FROM crm.customer_payments) <> 0 THEN RAISE EXCEPTION 'FALLO: sin crm se ve el CRM'; END IF;
  RAISE NOTICE 'OK sin el módulo crm no se ve el CRM (ni siquiera con fin)';
END $$;
SELECT set_config('app.modules','*',false) \gset
INSERT INTO platform.tenant_agents (tenant_id, name, agent_kind, api_key_prefix, api_key_hash, allowed_modules)
VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Ventas web','public','pk_crm1','hash',ARRAY['crm']);
DO $$ BEGIN
  INSERT INTO platform.tenant_agents (tenant_id, name, agent_kind, api_key_prefix, api_key_hash, allowed_modules)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Ventas web 2','public','pk_crm2','hash',ARRAY['crm','fin']);
  RAISE EXCEPTION 'FALLO: agente público con crm + fin';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK un agente público recibe crm (prospectos y cotizaciones) pero nunca fin: no ve cobros ni pagos a personal';
END $$;

-- ---------------- Pruebas negativas ----------------
DO $$ BEGIN
  INSERT INTO pos.shift_closings (tenant_id, branch_id, business_date, covers_from, covers_to, status, source_system, external_id)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','2026-11-25','2026-11-25','2026-11-25','pending','pos','cierre-1');
  RAISE EXCEPTION 'FALLO: se permitió external_id duplicado';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK idempotencia (source_system, external_id)';
END $$;

DO $$ BEGIN
  INSERT INTO inv.counts (tenant_id, location_id, count_date, covers_from, covers_to)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000003a1','2026-11-28','2026-11-28','2026-11-28');
  RAISE EXCEPTION 'FALLO: se permitió conteo traslapado';
EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'OK conteos no se traslapan';
END $$;

DO $$ BEGIN
  INSERT INTO bank.card_settlements (tenant_id, bank_account_id, settlement_ref, operation_date, gross_amount, net_amount)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000d1','R9','2026-11-26',100,90);
  RAISE EXCEPTION 'FALLO: LIQ sin cuadre bruto = neto + deducciones';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK cuadre LIQ POS';
END $$;

DO $$ BEGIN
  UPDATE platform.audit_log SET action = 'X';
  RAISE EXCEPTION 'FALLO: audit_log modificable';
EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'OK audit_log inmutable';
END $$;

DO $$ BEGIN
  INSERT INTO platform.tenant_agents (tenant_id, name, agent_kind, api_key_prefix, api_key_hash, allowed_modules)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','Reservas','public','pk_test1','hash',ARRAY['bank']);
  RAISE EXCEPTION 'FALLO: agente público con acceso a bancos';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK agente público sin caja/bancos/SAT';
END $$;

-- Restricción por módulo: un agente con solo 'inv' no ve bancos
SELECT set_config('app.modules','inv',false) \gset
DO $$ DECLARE n int; BEGIN
  SELECT count(*) INTO n FROM bank.movements;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: módulo inv ve bancos (%)', n; END IF;
  SELECT count(*) INTO n FROM inv.products;
  IF n = 0 THEN RAISE EXCEPTION 'FALLO: módulo inv no ve inventario'; END IF;
  RAISE NOTICE 'OK acceso por módulo';
END $$;
SELECT set_config('app.modules','*',false) \gset

-- ---------------- Tenant B: no ve nada de A ----------------
SELECT set_config('app.tenant_id','bbbbbbbb-0000-0000-0000-000000000002',false) \gset
DO $$ DECLARE n int; BEGIN
  SELECT (SELECT count(*) FROM pos.shift_closings) + (SELECT count(*) FROM bank.movements)
       + (SELECT count(*) FROM analytics.v_daily_sales_and_liquor) + (SELECT count(*) FROM platform.audit_log WHERE tenant_id <> platform.current_tenant_id())
       + (SELECT count(*) FROM platform.tenants WHERE slug = 'demo-a') INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: tenant B ve % filas de A', n; END IF;
  RAISE NOTICE 'OK aislamiento RLS entre negocios';
END $$;

DO $$ BEGIN
  INSERT INTO pos.shift_closings (tenant_id, branch_id, business_date, covers_from, covers_to)
  VALUES ('aaaaaaaa-0000-0000-0000-000000000001','a0000000-0000-0000-0000-0000000000b1','2026-11-30','2026-11-30','2026-11-30');
  RAISE EXCEPTION 'FALLO: B escribió en A';
EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'OK WITH CHECK impide escribir en otro tenant';
END $$;

INSERT INTO platform.branches (id, tenant_id, code, name) VALUES
 ('b0000000-0000-0000-0000-0000000000b1','bbbbbbbb-0000-0000-0000-000000000002','principal','Principal B');
DO $$ BEGIN
  INSERT INTO pos.terminals (tenant_id, branch_id, terminal_code, settles_to_bank_account_id)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002','b0000000-0000-0000-0000-0000000000b1','T-B','a0000000-0000-0000-0000-0000000000d1');
  RAISE EXCEPTION 'FALLO: FK cruzó negocios';
EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK FK compuesta impide referenciar datos de otro negocio';
END $$;

-- Contabilidad: tenant B no ve ni toca la contabilidad de A
DO $$ DECLARE n int; BEGIN
  SELECT (SELECT count(*) FROM acct.journal_entries) + (SELECT count(*) FROM acct.journal_lines)
       + (SELECT count(*) FROM acct.fiscal_periods) + (SELECT count(*) FROM acct.fixed_assets)
       + (SELECT count(*) FROM acct.tax_filings) + (SELECT count(*) FROM acct.labor_provisions)
       + (SELECT count(*) FROM analytics.v_trial_balance) + (SELECT count(*) FROM analytics.v_balance_sheet)
       + (SELECT count(*) FROM analytics.v_sat_libro_ventas) + (SELECT count(*) FROM analytics.v_sat_libro_compras)
       + (SELECT count(*) FROM analytics.v_labor_provisions_balance) + (SELECT count(*) FROM analytics.v_libro_diario) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: tenant B ve % filas contables de A', n; END IF;
  RAISE NOTICE 'OK aislamiento RLS de acct entre negocios';
END $$;
DO $$ BEGIN
  INSERT INTO acct.journal_lines (tenant_id, journal_entry_id, line_no, account_id, debit, credit)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002','a1000000-0000-0000-0000-0000000000e2',50,'a1000000-0000-0000-0000-000000000011',1,0);
  RAISE EXCEPTION 'FALLO: B escribió líneas en póliza de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN RAISE NOTICE 'OK B no puede escribir en pólizas de A';
END $$;
DO $$ BEGIN
  UPDATE acct.journal_entries SET description = 'hack' WHERE id = 'a1000000-0000-0000-0000-0000000000e2';
  IF FOUND THEN RAISE EXCEPTION 'FALLO: B modificó póliza de A'; END IF;
  RAISE NOTICE 'OK B no puede modificar pólizas de A (0 filas visibles)';
END $$;

-- v2.1: tenant B no ve ni toca caja chica ni POS en vivo de A
DO $$ DECLARE n int; BEGIN
  SELECT (SELECT count(*) FROM fin.petty_cash_funds) + (SELECT count(*) FROM fin.petty_cash_vouchers)
       + (SELECT count(*) FROM fin.petty_cash_counts) + (SELECT count(*) FROM fin.petty_cash_replenishments)
       + (SELECT count(*) FROM pos.dining_areas) + (SELECT count(*) FROM pos.tables)
       + (SELECT count(*) FROM pos.modifier_groups) + (SELECT count(*) FROM pos.modifiers)
       + (SELECT count(*) FROM pos.menu_item_modifier_groups) + (SELECT count(*) FROM pos.menu_combo_items)
       + (SELECT count(*) FROM pos.sale_line_modifiers) + (SELECT count(*) FROM pos.kitchen_tickets)
       + (SELECT count(*) FROM pos.kitchen_ticket_lines)
       + (SELECT count(*) FROM analytics.v_petty_cash_status) + (SELECT count(*) FROM analytics.v_pos_item_mix_and_modifiers) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: tenant B ve % filas de caja chica/POS de A', n; END IF;
  RAISE NOTICE 'OK aislamiento RLS de caja chica y POS en vivo entre negocios (13 tablas + 2 vistas)';
END $$;
DO $$ BEGIN
  INSERT INTO fin.petty_cash_vouchers (tenant_id, fund_id, amount, account_id, description, beneficiary_name) VALUES
   ('bbbbbbbb-0000-0000-0000-000000000002','a2000000-0000-0000-0000-0000000000f1',10,'a1000000-0000-0000-0000-000000000063','intruso','x');
  RAISE EXCEPTION 'FALLO: B creó un vale en el fondo de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN RAISE NOTICE 'OK B no puede crear vales en fondos de A';
END $$;
DO $$ BEGIN
  INSERT INTO pos.sale_line_modifiers (tenant_id, sale_line_id, modifier_id) VALUES
   ('bbbbbbbb-0000-0000-0000-000000000002','a3000000-0000-0000-0000-000000000061','a3000000-0000-0000-0000-0000000000b2');
  RAISE EXCEPTION 'FALLO: B escribió modificadores en ventas de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN RAISE NOTICE 'OK B no puede escribir modificadores en ventas de A';
END $$;


-- v2.2: tenant B no ve ni toca sociedad, préstamos ni distribuciones de A
DO $$ DECLARE n int; BEGIN
  SELECT (SELECT count(*) FROM fin.partners) + (SELECT count(*) FROM fin.partner_capital_movements) + (SELECT count(*) FROM fin.partner_loans)
       + (SELECT count(*) FROM fin.partner_loan_movements) + (SELECT count(*) FROM fin.distribution_runs) + (SELECT count(*) FROM fin.distribution_lines)
       + (SELECT count(*) FROM fin.profit_distributions)
       + (SELECT count(*) FROM analytics.v_partner_equity_and_distributions) + (SELECT count(*) FROM analytics.v_income_statement_full)
       + (SELECT count(*) FROM analytics.v_cash_flow_statement) + (SELECT count(*) FROM analytics.v_financial_ratios) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: tenant B ve % filas de sociedad/finanzas de A', n; END IF;
  RAISE NOTICE 'OK aislamiento RLS de sociedad, socios, distribuciones y 4 vistas nuevas entre negocios (7 tablas + 4 vistas)';
END $$;
DO $$ BEGIN
  INSERT INTO fin.partner_loan_movements (tenant_id, loan_id, movement_type, movement_date, amount)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002','a4000000-0000-0000-0000-0000000000d1','abono_capital','2026-12-20',1);
  RAISE EXCEPTION 'FALLO: B escribió en un préstamo de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN RAISE NOTICE 'OK B no puede registrar movimientos en préstamos de A';
END $$;
DO $$ BEGIN
  INSERT INTO fin.partner_capital_movements (tenant_id, partner_id, movement_type, amount, amount_gtq)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002','a4000000-0000-0000-0000-0000000000a1','aportacion_efectivo',100,100);
  RAISE EXCEPTION 'FALLO: B aportó capital a un socio de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN RAISE NOTICE 'OK B no puede mover capital de socios de A';
END $$;
DO $$ BEGIN
  INSERT INTO fin.distribution_lines (tenant_id, run_id, partner_id, share_pct, gross_amount, isr_pct)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002',(SELECT id FROM fin.distribution_runs LIMIT 1),'a4000000-0000-0000-0000-0000000000a1',10,1,5);
  RAISE EXCEPTION 'FALLO: B escribió líneas de distribución de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege OR not_null_violation THEN RAISE NOTICE 'OK B no puede escribir líneas en distribuciones de A';
END $$;

-- v2.3: tenant B no ve ni toca personas, planilla, evaluaciones ni clima de A
DO $$ DECLARE n bigint; BEGIN
  SELECT (SELECT count(*) FROM hr.departments) + (SELECT count(*) FROM hr.job_positions) + (SELECT count(*) FROM hr.job_descriptions)
       + (SELECT count(*) FROM hr.employee_movements) + (SELECT count(*) FROM hr.pay_concepts) + (SELECT count(*) FROM hr.employee_compensation)
       + (SELECT count(*) FROM hr.shift_templates) + (SELECT count(*) FROM hr.leave_types) + (SELECT count(*) FROM hr.vacation_balances)
       + (SELECT count(*) FROM hr.leave_requests) + (SELECT count(*) FROM hr.payroll_line_details) + (SELECT count(*) FROM hr.eval_templates)
       + (SELECT count(*) FROM hr.eval_sections) + (SELECT count(*) FROM hr.eval_factors) + (SELECT count(*) FROM hr.eval_factor_options)
       + (SELECT count(*) FROM hr.performance_cycles) + (SELECT count(*) FROM hr.performance_reviews) + (SELECT count(*) FROM hr.performance_review_answers)
       + (SELECT count(*) FROM hr.climate_templates) + (SELECT count(*) FROM hr.climate_dimensions) + (SELECT count(*) FROM hr.climate_questions)
       + (SELECT count(*) FROM hr.climate_question_options) + (SELECT count(*) FROM hr.climate_surveys) + (SELECT count(*) FROM hr.climate_responses)
       + (SELECT count(*) FROM hr.climate_response_answers)
       + (SELECT count(*) FROM analytics.v_hr_org_headcount) + (SELECT count(*) FROM analytics.v_hr_leave_and_attendance_summary)
       + (SELECT count(*) FROM analytics.v_hr_performance_summary) + (SELECT count(*) FROM analytics.v_hr_climate_results) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: tenant B ve % filas de RR. HH. de A', n; END IF;
  RAISE NOTICE 'OK aislamiento RLS de RR. HH. entre negocios (25 tablas nuevas + 4 vistas)';
END $$;
DO $$ BEGIN
  INSERT INTO hr.leave_requests (tenant_id, employee_id, leave_type_id, date_from, date_to) VALUES
   ('bbbbbbbb-0000-0000-0000-000000000002','a5000000-0000-0000-0000-000000000f03',
    (SELECT id FROM hr.leave_types LIMIT 1),'2026-12-29','2026-12-29');
  RAISE EXCEPTION 'FALLO: B registró una ausencia a un colaborador de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege OR not_null_violation THEN RAISE NOTICE 'OK B no puede registrar ausencias a colaboradores de A';
END $$;
DO $$ BEGIN
  INSERT INTO hr.climate_responses (tenant_id, survey_id, respondent_hash) VALUES
   ('bbbbbbbb-0000-0000-0000-000000000002','a5000000-0000-0000-0000-000000002402', repeat('c', 64));
  RAISE EXCEPTION 'FALLO: B respondió una encuesta de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege OR SQLSTATE 'HR013' THEN RAISE NOTICE 'OK B no puede responder encuestas de clima de A';
END $$;

-- CRM (v2.4): B no ve ni escribe nada del CRM de A
DO $$ DECLARE n int; BEGIN
  SELECT (SELECT count(*) FROM crm.customer_types) + (SELECT count(*) FROM crm.leads) + (SELECT count(*) FROM crm.customer_contacts)
       + (SELECT count(*) FROM crm.pipelines) + (SELECT count(*) FROM crm.pipeline_stages) + (SELECT count(*) FROM crm.deals)
       + (SELECT count(*) FROM crm.deal_stage_history) + (SELECT count(*) FROM crm.activities) + (SELECT count(*) FROM crm.quotes)
       + (SELECT count(*) FROM crm.quote_lines) + (SELECT count(*) FROM crm.sales_orders) + (SELECT count(*) FROM crm.payment_schedules)
       + (SELECT count(*) FROM crm.customer_payments) + (SELECT count(*) FROM crm.engagements) + (SELECT count(*) FROM crm.engagement_staff)
       + (SELECT count(*) FROM crm.engagement_expenses) + (SELECT count(*) FROM analytics.v_crm_pipeline_summary)
       + (SELECT count(*) FROM analytics.v_crm_receivables_and_advances) + (SELECT count(*) FROM analytics.v_crm_engagement_profitability) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'FALLO: B ve % filas del CRM de A', n; END IF;
  RAISE NOTICE 'OK B no ve ninguna de las 16 tablas del CRM ni sus 3 vistas';
END $$;
DO $$ BEGIN
  INSERT INTO crm.customer_payments (tenant_id, sales_order_id, customer_id, payment_date, amount)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002', (SELECT id FROM crm.sales_orders LIMIT 1), NULL, '2026-12-01', 10);
  RAISE EXCEPTION 'FALLO: B registró un cobro';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege OR not_null_violation THEN RAISE NOTICE 'OK B no puede registrar cobros en contratos de A';
END $$;
DO $$ BEGIN
  INSERT INTO crm.engagement_staff (tenant_id, engagement_id, employee_id, staff_role, agreed_rate)
  VALUES ('bbbbbbbb-0000-0000-0000-000000000002', 'a6000000-0000-0000-0000-000000000701', 'a5000000-0000-0000-0000-000000000f02', 'mesero', 100);
  RAISE EXCEPTION 'FALLO: B asignó personal a un evento de A';
EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN RAISE NOTICE 'OK B no puede asignar personal a eventos de A';
END $$;
DO $$ BEGIN
  PERFORM crm.convert_lead('a6000000-0000-0000-0000-000000000302');
  RAISE EXCEPTION 'FALLO: B convirtió un prospecto de A';
EXCEPTION WHEN SQLSTATE 'CR001' THEN RAISE NOTICE 'OK B no puede convertir prospectos de A';
END $$;

\echo '--- 9. get_process (tenant stable -> v1.0):'
SELECT process_key, version FROM platform.get_process('caja.cierre_turno');

-- Sin contexto de tenant: nada visible
RESET ROLE;
SET ROLE test_api;
SELECT set_config('app.tenant_id','',false) \gset
DO $$ BEGIN
  IF (SELECT count(*) FROM pos.shift_closings) <> 0 THEN RAISE EXCEPTION 'FALLO: sin contexto ve datos'; END IF;
  RAISE NOTICE 'OK sin contexto = sin datos';
END $$;
\echo 'PRUEBAS DE HUMO COMPLETADAS'
