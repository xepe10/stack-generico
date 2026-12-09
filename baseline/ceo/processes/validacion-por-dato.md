# Validación, mapeo y activación por dato recibido

- **Agente dueño:** CEO (orquestador) (`ceo`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `ceo-validar-mapear-activar`

## Disparador

Cada dato que llega en el onboarding o de un conector.

## Entradas

- Dato recibido

## Pasos

1. Ciclo: recibir → validar → mapear → registrar problemas → pedir aprobación → evaluar «listo» (skill `ceo-validar-mapear-activar`).

## Salidas

- Registro en la tabla del dueño
- Problemas de calidad registrados
- Agente activado si cumple su criterio

## Tablas

- Ver tabla resumen abajo

## A quién entrega

- Agente dueño de la tabla destino

## Escalación

- Problema de calidad → se reporta, no se corrige solo (RF-11).

## Reglas y tabla resumen (copiadas de la GUIA 3.2 a 3.4)

### 3.2 Reglas de validación concretas

| Dato | Reglas de validación |
|---|---|
| NIT (negocio, proveedores, clientes) | (1) Normalizar: sin guiones ni espacios, `K` en mayúscula. (2) Formato del dominio `core.nit`: `^(CF|[0-9]{2,13}|[0-9]{1,12}K)$`. (3) `CF` (consumidor final) no se acepta para el negocio ni para un proveedor. (4) Dígito verificador por módulo 11: se multiplican los dígitos del cuerpo, de derecha a izquierda, por 2, 3, 4…; se suman; el verificador es (11 − suma mod 11) mod 11, y si da 10 corresponde a `K`. (5) Para el negocio, el NIT debe coincidir con el del emisor en un DTE emitido o en el RTU. Si se consultará el registro de la SAT para confirmarlo es **[por definir]**. |
| Razón social | Debe coincidir con la del DTE o el RTU; se guarda tal como aparece en el documento fiscal, sin abreviar. |
| Perfil fiscal | `vat_regime` es `iva_general` o `pequeno_contribuyente`; si es `iva_general`, `isr_regime` es obligatorio (`isr_sobre_utilidades` o `isr_opcional_simplificado`); `iso_applies` solo con `isr_sobre_utilidades` (CHECK de `acct.tax_profiles`). |
| Usuarios | `phone_whatsapp` cumple `^\+?[0-9]{8,15}$` y es único por tenant; `email` con formato válido; `role` es `owner`, `admin`, `accountant`, `cashier`, `manager` o `readonly`; `approval_limit` NULL significa sin límite. |
| Sucursales | `code` único por tenant; `business_day_cutoff` como hora válida; zona horaria NULL hereda la del tenant. |
| Cuentas bancarias | `account_type` es `monetaria`, `ahorro`, `tarjeta_credito`, `inversion` u `otra`; moneda de 3 letras (`core.currency_code`); el número completo no se pide por chat: basta `account_last4` y el banco. |
| Saldos de apertura (bancos) | El saldo de apertura es el saldo final del estado de cuenta a la fecha de corte, no un valor estimado. La fecha de corte es la misma para todas las cuentas y cae dentro de un periodo fiscal abierto. Se guarda en `fin.money_accounts.opening_balance` de la cuenta de dinero ligada (`bank_account_id`) y como foto en `bank.balance_snapshots`. Si el cliente no tiene el estado de cuenta, el saldo queda como faltante. |
| Saldos de apertura (contables) | Póliza `acct.journal_entries` con `entry_type = 'apertura'`: la base exige partida doble y periodo válido (guardián de pólizas de `erp_06_acct_logic.sql`). Las cuentas de banco y caja de la póliza deben cuadrar con los saldos de apertura de `fin.money_accounts`. Se contabiliza solo con aprobación (`post_journal_entry`) y con el balance del contador como respaldo. |
| Catálogo de cuentas | `code` único; cada cuenta con `account_class`; si no se indica `normal_balance`, la base lo deduce (`acct.fn_account_defaults`); solo las cuentas de detalle reciben movimientos (`allow_posting`). |
| Empleados | Si `document_type = 'DPI'`, `document_number` tiene 13 dígitos; `national_id_last4` son 4 dígitos (DPI enmascarado); `base_salary` no negativo; `contract_type = 'plazo_fijo'` exige `contract_end_date`; `weekly_hours` entre 0 y 72; `termination_date` posterior a `hire_date`. |
| Proveedores | NIT válido (regla de arriba); sin duplicados por NIT; `supplier_type` dentro de la lista de la base (`liquor`, `food_supplies`, `services`, `utilities`, `rent`, `government`, `payroll_related`, `other`, `goods`). |
| Productos e inventario | `product_type` y `cost_method` dentro de sus listas; costo de Q0.01 o cero → `cost_zero_or_min`; SKU sin categoría → `missing_category`; existencia negativa → `negative_stock`. Se reportan y no se corrigen solos (RF-11, sección 2.2 punto 5). |
| Regla de fecha de negocio | Se registra en `platform.date_attribution_rules` (por ejemplo, en un cliente de referencia, kardex N+1: `offset_days` y `carry_forward_empty`), nunca en las instrucciones del agente (4.c). |
| Cierres y ventas del POS | Totales importados iguales a los del sistema origen (sección 6 paso 8); cuadre esperado contra contado con el umbral del cliente (RF-05). |
| DTE (FEL) | En los emitidos, el NIT del emisor es el del negocio; en los recibidos, el NIT del emisor se vincula con un proveedor; sin duplicados por número de autorización; diferencias contra el POS → `fel_pos_mismatch`. |
| Métodos de pago | `kind` dentro de `cash`, `card`, `transfer`, `crypto`, `courtesy`, `voucher`, `other`; procesador y comisión (`fee_pct`) indicados por el cliente, nunca supuestos. |
| Documentos legales | Tipo dentro de la lista de la v1.8 (patente de comercio, licencia sanitaria, licencia de expendio de licor, permiso municipal, contrato con proveedor, contrato con el local); vencimiento posterior a la emisión; archivo guardado en el bucket privado del cliente. |
| Configuración | Clave y módulo con `valid_from`; nunca se guarda dentro de un proceso compartido (RNF-21). |

### 3.3 Criterios de «listo» por agente

| Agente | Se activa cuando… |
|---|---|
| CEO | Tenant creado, al menos un usuario `owner` con WhatsApp y canal vinculado. |
| WhatsApp / mensajería | Conector `messaging` en estado `active` y una prueba de mensaje recibida y respondida. |
| Caja/POS | Sucursal con hora de corte, unidades de negocio, métodos de pago ligados a sus cuentas de dinero, conector o procedimiento de cierre definido y un cierre de prueba que cuadra contra la fuente. |
| Bancos | Cada cuenta registrada con saldo de apertura validado y un estado de cuenta ingerido sin duplicados. |
| Finanzas y Contabilidad | Perfil fiscal, tasas sembradas, ejercicio abierto, catálogo de cuentas cargado, cuentas de dinero con saldo de apertura y póliza de apertura aprobada (o marcada como faltante con visto bueno del dueño). |
| RRHH | Empleados cargados sin errores de validación, conceptos de planilla y tipos de ausencia sembrados; para planilla, conceptos mapeados a cuentas. |
| Operaciones | Empleados y organigrama disponibles; plantillas de turno definidas. |
| Compras | Proveedores cargados y deduplicados; productos con mínimos. |
| Inventario | Productos con categoría, unidad y costo válido; bodegas o barras; conteo inicial o existencias de arranque; regla de fecha de negocio registrada si aplica. |
| Facturación | NIT del negocio validado y DTE de prueba ingeridos y vinculados. |
| Ventas | Reglas de contabilización del CRM sembradas; clientes cargados si el cliente los tiene. |
| Proyectos / Eventos | Ventas activo y empleados cargados. |
| Legal y Cumplimiento | Migración de `legal` aplicada **[por definir]**, bucket privado creado y al menos un documento registrado con su vencimiento. |
| Marketing / Mantenimiento | Alcance, conexiones y tablas propias definidas con el cliente **[por definir]**. |
| Analítica | Al menos Caja/POS activo y vistas de `analytics` devolviendo datos del tenant. |

### 3.4 Tabla resumen: dato → validación → tabla destino → agente activado

| Dato recibido | Validación principal | Tabla destino | Agente activado |
|---|---|---|---|
| Fuente de datos | Decisión 18 aplicada; prueba de humo OK en base nueva | (infraestructura) | — |
| Nombre comercial, slug | Slug único y con formato | `platform.tenants` | CEO |
| Razón social y NIT | `core.nit` + dígito verificador + coincidencia con DTE/RTU | `platform.tenants`, `acct.tax_profiles` | Finanzas y Contabilidad, Facturación |
| Régimen fiscal y certificador FEL | CHECK de regímenes | `acct.tax_profiles` | Finanzas y Contabilidad |
| Sucursales y hora de corte | Código único, hora válida | `platform.branches` | Caja/POS |
| Unidades de negocio | Tipo dentro de la lista | `core.business_units` | Caja/POS |
| Usuarios y aprobadores | Teléfono, correo y rol válidos | `platform.app_users` | CEO |
| WhatsApp | Vinculación activa | `platform.connectors` (`messaging`) | WhatsApp / mensajería |
| Hojas e historial | Totales iguales a la fuente | `platform.raw_ingestions` → tablas de cada dominio | Analítica y agente de cada dominio |
| Cuentas bancarias | Tipo, moneda, últimos 4 dígitos | `bank.bank_accounts` | Bancos |
| Estados de cuenta | Sin duplicados, saldo final cuadra | `bank.statements`, `bank.movements`, `bank.balance_snapshots` | Bancos |
| Saldos de apertura | Fecha de corte única y respaldo | `fin.money_accounts.opening_balance`, póliza `apertura` en `acct.journal_entries` | Finanzas y Contabilidad |
| Catálogo de cuentas | Código único, clase de cuenta | `fin.accounts` | Finanzas y Contabilidad |
| Empleados | DPI, contrato, salario | `hr.employees`, `hr.departments`, `hr.job_positions` | RRHH, Operaciones |
| Planilla | Conceptos con cuentas | `hr.pay_concepts`, `hr.employee_compensation` | RRHH |
| Proveedores | NIT válido y sin duplicados | `core.suppliers` | Compras |
| Conexión POS y métodos de pago | Prueba de cierre; `kind` válido | `platform.connectors` (`pos`), `core.payment_methods` | Caja/POS |
| Cierres y ventas | Cuadre y umbral | `pos.shift_closings`, `pos.sales` y relacionadas | Caja/POS |
| DTE emitidos y recibidos | NIT emisor/receptor, autorización única | `fel.documents`, `fel.document_lines`, `fel.withholdings` | Facturación |
| Maestro de productos y kardex | Costo, categoría, existencias | `inv.products`, `inv.categories`, `inv.units`, `inv.locations`, `inv.movements`, `inv.counts` | Inventario |
| Mínimos y pedidos | Mínimos definidos | `inv.products.min_stock`, `inv.purchases` | Compras |
| Regla de fecha de negocio | Dominio permitido | `platform.date_attribution_rules` | Inventario |
| Menú, combos y modificadores | Precio y unidad de negocio | `pos.menu_items` y relacionadas | Caja/POS |
| Recetas | Ítem de menú existente | `inv.recipes`, `inv.recipe_lines` | Inventario |
| Clientes y cotizaciones | NIT válido si lo hay | `core.customers`, `crm.*` | Ventas |
| Eventos | Cliente y orden de venta existentes | `pos.events`, `crm.engagements` | Proyectos / Eventos |
| Documentos legales | Tipo, fechas y archivo privado | `legal.documents`, `legal.document_renewals` (propuestas) | Legal y Cumplimiento |
| Socios | Participaciones | `fin.partners` | CEO |
| Biométrico | Marcas sin duplicados | `hr.attendance_punches` | Operaciones |
| Reportes, umbrales y aprobaciones | Clave, módulo y vigencia | `platform.tenant_configs` | CEO, Analítica y todos |

## Pendientes

- Sin pendientes registrados.

## Fuentes

- GUIA 3.1 a 3.4
