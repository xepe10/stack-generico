# Barmin — Decisiones abiertas y pendientes (línea base)

- **Versión:** v0.3.0
- **Alcance:** solo lo genérico (`baseline/` y `clients/_template/`). Las contradicciones y pendientes de un cliente concreto viven en la cuenta de Grok Bot de ese cliente (`docs/decisiones-abiertas.md` allí).

## Decisiones vigentes de instalación y personalización (26/12/2026)

- **Línea base y personalizaciones:** **Resuelto.** Por ahora Barmin funciona **sin forks por cliente**. `xepe10/stack-generico` es la línea base pública de solo lectura, que Barmin CEO obtiene automáticamente por HTTPS sin conectar GitHub. Las personalizaciones y los skills de cada cliente se guardan en su propia cuenta de Grok Bot y se respaldan en el Supabase de ese cliente.
- **Conexión a Supabase:** **Resuelto.** Se usa el skill de servidor de Supabase, sin el conector MCP de Supabase, con `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWKS_URL` y `SUPABASE_DB_URL` guardadas como `env_secret` en la bóveda del cliente. `SUPABASE_DB_URL`, agregada el 26/12/2026, permite aplicar las migraciones directamente con `psql "$SUPABASE_DB_URL"`.

- **Creación de la base y comunicación con el cliente:** **Resuelto.** Barmin CEO crea automáticamente solo `erp_01_platform_base.sql` y agrega los demás módulos cuando el cliente activa cada área. Al cliente final se le habla siempre en español sencillo, sin términos técnicos.

- **Conexión a WhatsApp:** **Resuelto.** Para conectar WhatsApp se piden únicamente `EVOLUTION_API_URL`, `EVOLUTION_INSTANCE_NAME` y `EVOLUTION_INSTANCE_TOKEN`, guardadas como `env_secret` en la bóveda del cliente. El bot del cliente se conecta **únicamente** a `EVOLUTION_INSTANCE_NAME` usando `EVOLUTION_INSTANCE_TOKEN`. Nunca pide ni guarda la clave global de Evolution API, y nunca lista, crea, elimina ni accede a otras instancias del servidor compartido de Evolution API. Al cliente se le habla siempre en español sencillo, sin términos técnicos, y nunca se imprimen ni se exponen los valores de estas variables en chats, logs, archivos, memorias o respaldos.

- **Inventario de sistemas y creación de agentes:** **Resuelto (27/12/2026), RF-37.** Barmin CEO pregunta por iniciativa propia qué sistemas usa el negocio y cómo acceder a ellos. Crea el bot real de cada área con `CreateAgent` en el mismo turno en que esa área tenga sus datos mínimos y su acceso. Orden recomendado: **WhatsApp → Caja/POS → Inventario → Facturación → Bancos → Analítica → el resto**. No crea agentes para áreas que el cliente no usa.

## Pendientes más importantes

1. **Base compartida o una por cliente** (decisión 18). Bloquea cómo se aplica la personalización libre del esquema (RF-30) y la bitácora de migraciones.
2. **Permiso del CEO en `platform`** durante el despliegue y quién valida y aprueba el paso a `active` (RF-40, RF-41; GUIA 4.3 #3).
3. **Empaquetado de agentes:** un agente modular o varios (decisiones 15 y 17).
4. **Dueño de la tesorería** (`fin.transactions`) en el cierre de día: Finanzas según el Anexo A; Caja y Bancos en un cliente de referencia.
5. **Sincronización repo → `platform.process_catalog`** y ampliar los CHECK de `area` y `module` para Ventas, Compras, Operaciones, Proyectos, Legal, Marketing y Mantenimiento.
6. **Canal seguro de credenciales y 2FA** de banca y SAT (sección 6 paso 5, decisión 14).
7. **Hosting persistente de Evolution API** (decisión 2).
8. **Brechas de tablas:** migración `legal`, presupuestos de compra, recepción separada, bitácora de migraciones y matriz por cliente.

## Decisiones abiertas de la REQ v1.9 (sección 10)

1. **Proveedor de base de datos:** **Resuelto (26/12/2026):** cada cliente tiene su propia base de datos en Supabase. ¿Se confirma además el aislamiento por `tenant_id` + RLS?
2. **Hosting:** ¿qué VPS o cloud se usará para el Evolution API central, los conectores y la API/MCP? ¿Quién lo opera?
3. **WhatsApp:** **Resuelto (26/12/2026):** Evolution API central, con una instancia exclusiva por cliente y las tres variables de conexión guardadas en la bóveda.
4. **Conectores prioritarios:** ¿qué POS, sistemas de inventario y bancos se soportan primero?
5. **{app_finanzas}:** ¿sigue como herramienta operativa o se reemplaza por completo con la base de datos?
6. **Dashboard:** **Resuelto (26/12/2026):** Grok Bot Pages o tablero web, conectado en modo de solo lectura a la base de Supabase de cada cliente.
7. **Precios y niveles:** estructura final de setup y mensualidad, y qué incluye cada nivel.
8. **Figura legal:** ¿qué entidad comercializa el producto y factura a los clientes (FEL)? ¿Qué relación tiene con el cliente de referencia?
9. **Cliente piloto para la Fase 2:** ¿qué negocio y con qué herramientas?
10. **Nombre comercial** del producto: **Resuelto (26/12/2026):** **Barmin** ([barmin.ai](https://barmin.ai)). Reemplaza el nombre provisional anterior.
11. **Alcance de FEL:** ¿solo lectura o registro de DTE, o también emisión en el futuro?
12. **Contratos:** plantilla de acuerdo de servicio y de tratamiento de datos (¿asesoría legal?).
13. **Modelo de operación de agentes (sección 4.g):** **DECIDIDO: Opción A** (una cuenta de Grok Bot por cliente, administrada por nosotros, con WhatsApp + dashboard como interfaz). Queda pendiente: ¿quién es el titular de cada cuenta y cómo se factura o cubre su consumo? ¿Qué criterio de volumen activaría la evaluación de la Opción B?
14. **Logins y 2FA en la Opción A:** ¿cómo se resuelven los pasos que requieren al dueño (banco, SAT): códigos por WhatsApp, carga de archivos, API o exportaciones del proveedor, u otra vía?
15. **Arquitectura de agentes por cliente (sección 4.h):** ¿un agente único modular como estándar (recomendado) o varios agentes especializados por cliente? ¿Con qué criterio se divide para clientes grandes? ¿Se consolida el cliente de referencia en un solo agente después de la Fase 0?
16. **Extensiones por cliente (sección 4.j y 7.2):** ¿cómo se cotizan los add-ons y qué pasa con el cobro cuando una extensión se integra al núcleo?
17. **Interlocución del cliente con los agentes (sección 4.k):** ¿el cliente le habla a cada agente directamente o a un solo agente que coordina a los demás? **PENDIENTE de decisión del dueño del producto.**
18. **Una base de datos por cliente (sección 4.k):** el proyecto de Supabase desplegado hoy es una base compartida multi-tenant con RLS por tenant. Pasar a una base separada por cliente implica desplegar la línea base en un proyecto o una base de datos por cliente. ¿Se confirma ese modelo y en qué momento se hace el cambio?
19. **Ownership de tablas (sección 4.k y Anexo A):** **Resuelto por las decisiones del dueño del producto (7/12/2026 y 8/12/2026):** Finanzas y Contabilidad es dueño de `acct` y de la parte financiera de `fin` (tesorería, cuentas por pagar y cobrar, caja chica, presupuesto e indicadores); Operaciones es dueño de turnos, horarios y asistencia (`hr`) y del piso del POS (salones, mesas y comandas); Ventas es dueño del CRM comercial (`crm`); Proyectos es dueño de los eventos privados (`pos`) y de la ejecución de eventos o proyectos (`crm.engagements` y relacionadas); Barmin CEO es dueño de la sociedad (`fin.partners` y relacionadas). **Actualización 8/12/2026:** el dueño confirmó que `acct.labor_provisions` se queda con Finanzas y Contabilidad y que Recursos Humanos solo la lee. Las 9 tablas que estaban sin dueño pasan a Caja, que ya cubre caja y POS. Compras es dueño de escritura de las órdenes de compra y sus líneas (`inv.purchases`, `inv.purchase_lines`), e Inventario actualiza solo los campos de recepción de `inv.purchases` y es dueño de los movimientos (incluida la carga de lo recibido), los conteos, las producciones y los costos de inventario. **Legal y Cumplimiento (8/12/2026):** el dueño decidió que sus datos estructurados van en tablas propias de un esquema legal (`legal`) en la base de cada cliente, con Legal y Cumplimiento como dueño de escritura. Se proponen `legal.documents` (documentos, licencias, permisos y contratos) y `legal.document_renewals` (alertas y renovaciones), que todavía no existen en las migraciones. Los archivos escaneados van en Supabase Storage, en un bucket privado por cliente, con acceso solo por URLs firmadas que vencen; Cloudflare R2 queda como alternativa futura. **Sigue abierto:** ¿Se confirman las asignaciones marcadas como propuesta (conciliaciones en Bancos, evidencias de WhatsApp, recetas en Inventario, clientes en Ventas y proveedores en Compras)? Quedan como brechas de la línea base: no hay una tabla de recepción separada de la orden de compra, y no hay una tabla de presupuestos de compra (`fin.budgets` es el presupuesto financiero).

## Pendientes por archivo

### `baseline/schema/README.md`

- PENDIENTE: Migración del esquema `legal` (RF-33, RF-34).
- PENDIENTE: CHECK de `platform.process_catalog.area` sin Ventas, Compras, Operaciones, Proyectos, Legal, Marketing ni Mantenimiento (GUIA 1.4).
- PENDIENTE: CHECK de `platform.tenant_modules.module` sin `legal`.
- PENDIENTE: Tablas para la bitácora de migraciones por cliente (RF-31) y la matriz agente-tablas del cliente (RF-32).
- PENDIENTE: Tabla de presupuestos de compra y tabla de recepción separada (REQ 4.k).
- PENDIENTE: `connector_type` para correo (GUIA 2.2 paso 6).

### `baseline/ceo/AGENT.md`

- PENDIENTE: Si el CEO puede escribir en `platform` durante el despliegue o solo propone y el operador aplica [GUIA 0, 4.3 #3].
- PENDIENTE: Dónde se registra el checklist de onboarding (RF-35) [REQ 4.l].
- PENDIENTE: Criterios detallados de validación y quién valida (RF-40) [REQ 4.l].
- PENDIENTE: Quién aprueba el paso de `onboarding` a `active` (RF-41) [REQ 4.l].
- PENDIENTE: Interlocución del cliente: con cada agente o solo con el CEO (decisión 17) [REQ 10].
- PENDIENTE: Quién es dueño del chequeo semanal del respaldo del POS: el CEO (REQ 4.k) o Caja (perfil de Caja).

### `baseline/ceo/skills/ceo-chequeo-respaldo-pos.md`

- PENDIENTE: Dueño del chequeo: REQ 4.k lo pone en el CEO y el perfil de Caja en Caja.
- PENDIENTE: Día y hora del chequeo.

### `baseline/ceo/skills/ceo-desplegar-cliente.md`

- PENDIENTE: Dónde se registra el checklist (RF-35).
- PENDIENTE: Criterios de validación y quién valida (RF-40).
- PENDIENTE: Quién aprueba el paso a active (RF-41).
- PENDIENTE: Si el CEO escribe en `platform` o solo propone.

### `baseline/ceo/skills/ceo-enrutar-solicitudes-aprobaciones.md`

- PENDIENTE: Interlocución del cliente: con cada agente o solo con el CEO (decisión 17).

### `baseline/ceo/skills/ceo-liberar-version.md`

- PENDIENTE: En el seed actual, el cliente de referencia queda con `release_channel = stable` (valor por defecto), aunque la 4.i lo define como `canary`.

### `baseline/ceo/skills/ceo-onboarding-interactivo.md`

- PENDIENTE: Canal seguro para que el cliente ingrese credenciales (sección 6 paso 5, decisión 14).
- PENDIENTE: Plantilla de contrato (decisión 12).

### `baseline/ceo/skills/ceo-sociedad-gobierno.md`

- PENDIENTE: Calendario de distribución y política de reservas (no está en las fuentes).

### `baseline/ceo/skills/generar-skills-cliente.md`

- 2. Rellenar `clients/<slug>/client.yaml` con las respuestas del onboarding: tenant (slug, nombre, NIT si lo dio, `tenant_id` cuando exista), sistemas conectados (pasos 5, 7, 8, 12, 13, 14, 18), grupos de WhatsApp (paso 5 y la estructura recomendada), horarios y umbrales (paso 19) y agentes activos (criterio de «listo»). Lo que no se tenga queda como `PENDIENTE`.
- No inventar: lo que el cliente no dio queda como `PENDIENTE`.
- PENDIENTE: El CHECK de `platform.process_catalog.area` solo acepta caja, inventario, bancos, facturacion, analitica, mensajeria, planilla, contabilidad, orquestador y extension; las áreas nuevas usan `extension` hasta ampliarlo.
- PENDIENTE: Quién registra en `platform.process_catalog` (hoy la tabla es del operador de la plataforma).
- PENDIENTE: Herramienta que publica el contenido del repo en `platform.process_catalog` (no existe).

### `baseline/ceo/processes/despliegue-cliente.md`

- PENDIENTE: Permiso del CEO en `platform`.

### `baseline/ceo/processes/liberacion-de-version.md`

- PENDIENTE: Herramienta que sincroniza el repo con `platform.process_catalog` (no existe).
- PENDIENTE: el cliente de referencia está en `stable` por defecto en el seed; pasarlo a `canary`.

### `baseline/ceo/processes/paso-a-active.md`

- PENDIENTE: Quién valida y quién aprueba (RF-40, RF-41).
- PENDIENTE: Registro del cambio de estado en auditoría (GUIA 4.2).
- PENDIENTE: Duración de la corrida en paralelo.

### `baseline/agents/proyectos/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- Ninguna propia; calendario o agenda de eventos — PENDIENTE [GUIA 1.6.10].
- PENDIENTE: Si algún cliente necesita Eventos separado de Proyectos [GUIA 4.3 #17]. Para la línea base está decidido que van juntos (MEM 8/12).
- PENDIENTE: Calendario o agenda de eventos [GUIA 1.6.10].
- PENDIENTE: Cómo pide Proyectos insumos a Compras y personal a Operaciones/RRHH (no hay proceso en las fuentes; ver flujo eventos-proyectos).

### `baseline/agents/caja-pos/AGENT.md`

- PENDIENTE: Valor del umbral de diferencia de caja por cliente [GUIA 2.2 paso 19].
- PENDIENTE: Quién escribe el efectivo y la tarjeta en tesorería (`fin.transactions`): el Anexo A pone a Finanzas como dueño y a Caja como lector, pero en un cliente de referencia Caja registra en {app_finanzas}.
- PENDIENTE: Si el chequeo semanal del respaldo del POS es de Caja (perfil) o del CEO (REQ 4.k).
- PENDIENTE: Confirmar `pos.terminals` en Caja (propuesta).

### `baseline/agents/caja-pos/skills/caja-aviso-faltantes.md`

- PENDIENTE: Hora del chequeo por cliente.
- PENDIENTE: Grupo de destino del aviso (propuesta de la oferta).

### `baseline/agents/caja-pos/skills/caja-cierre-turno.md`

- PENDIENTE: Quién asienta el efectivo y la tarjeta en tesorería (`fin.transactions` es de Finanzas en el Anexo A).

### `baseline/agents/whatsapp/AGENT.md`

- PENDIENTE: Hosting persistente del Evolution API central (decisión 2) [GUIA 1.6.2].
- PENDIENTE: Reglas de ruteo hacia Inventario, Bancos y otros, «cuando el dueño las defina» [PERFIL-WhatsApp].
- PENDIENTE: Confirmar `core.attachments` en WhatsApp (propuesta, decisión 19).

### `baseline/agents/mantenimiento/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- Lecturas que la GUIA 1.6.13 agrega y que el Anexo A no lista: `acct.fixed_assets`, `core.suppliers`. PENDIENTE: agregarlas al Anexo A.
- Proveedores de servicio (`core.suppliers`, solo lectura) — PENDIENTE [GUIA 1.6.13].
- Recordatorios de mantenimiento preventivo — PENDIENTE [GUIA 1.6.13].
- Alcance, conexiones y tablas propias definidas con el cliente — PENDIENTE [GUIA 3.3].
- PENDIENTE: no hay procesos respaldados por las fuentes para este agente.
- PENDIENTE: Tablas propias (por ejemplo un plan preventivo) y su registro en la matriz [GUIA 1.6.13].
- PENDIENTE: Rutinas y procesos de Mantenimiento [GUIA 4.3 #16].

### `baseline/agents/mantenimiento/skills/mantenimiento-registro-equipos.md`

- PENDIENTE: Tabla del plan preventivo (no existe en la línea base).
- PENDIENTE: Recordatorios.

### `baseline/agents/mantenimiento/processes/README.md`

- PENDIENTE: ninguna fuente describe procesos de este agente. Se definen con el primer cliente que lo active y, si se repiten, se promueven a la línea base (ver `docs/reglas-skills.md`).

### `baseline/agents/analitica/AGENT.md`

- Dashboard — PENDIENTE (decisión 6) [GUIA 1.6.14].
- PENDIENTE: El perfil de Analítica dice «reporte diario 14:30»; lo vigente son lotes jueves/lunes a las 14:07 (corregir el perfil).
- PENDIENTE: La oferta promete un reporte «cada día» con venta, costo de insumos y % de licor; el cliente de referencia hoy lo recibe dos veces por semana. Definir si el reporte diario es parte de la línea base.
- PENDIENTE: Quién dispara el lote: en las conversaciones lo pide el CEO a Analítica; la memoria dice que Analítica lo manda.
- PENDIENTE: Métrica «costo de insumos» y «% de utilización del licor»: no hay fórmula en las fuentes.

### `baseline/agents/analitica/skills/analitica-reporte-diario-grupo.md`

- PENDIENTE: Es una promesa de la oferta comercial; en un cliente de referencia hoy corre como lotes dos veces por semana.
- PENDIENTE: Fórmulas de «costo de insumos» y «% de utilización del licor».
- PENDIENTE: Grupo y hora de publicación por cliente.

### `baseline/agents/rrhh/AGENT.md`

- PENDIENTE: Si la planilla entra en alcance para clientes nuevos (REQ 3.3 la deja fuera) [GUIA 1.6.7].
- PENDIENTE: Periodicidad de planilla por cliente.
- PENDIENTE: Confirmar las asignaciones de `hr` en RRHH (propuesto).

### `baseline/agents/rrhh/skills/rrhh-planilla.md`

- PENDIENTE: Alcance de planilla para clientes nuevos (REQ 3.3).
- PENDIENTE: Periodicidad.

### `baseline/agents/rrhh/processes/preparacion-de-planilla.md`

- PENDIENTE: Alcance y periodicidad.

### `baseline/agents/finanzas-contabilidad/AGENT.md`

- PENDIENTE: Si la contabilidad fiscal entra en alcance para clientes nuevos (REQ 3.3 la deja fuera; la línea base trae `acct`) [GUIA 1.5].
- PENDIENTE: Plantilla de catálogo de cuentas para clientes sin uno [GUIA 4.3 #13].
- PENDIENTE: Si {app_finanzas} sigue como herramienta o se reemplaza (decisión 5).
- PENDIENTE: Días del mes en que corren el cierre, la depreciación y las provisiones (no están en las fuentes).

### `baseline/agents/finanzas-contabilidad/skills/finanzas-cierre-periodo.md`

- PENDIENTE: Día del mes del cierre.
- PENDIENTE: Alcance fiscal para clientes nuevos (REQ 3.3).

### `baseline/agents/finanzas-contabilidad/skills/finanzas-cuentas-por-pagar.md`

- PENDIENTE: Disparador exacto (al llegar el DTE o al recibir la compra): no está definido.

### `baseline/agents/finanzas-contabilidad/skills/finanzas-tesoreria.md`

- PENDIENTE: Si la {app_finanzas} actual sigue como herramienta (decisión 5).
- PENDIENTE: Quién escribe el efectivo del cierre y la tarjeta liquidada (hoy, en el cliente de referencia, lo hacen Caja y Bancos en su app de finanzas).

### `baseline/agents/finanzas-contabilidad/processes/cierre-de-periodo.md`

- PENDIENTE: Día del cierre.
- PENDIENTE: Alcance fiscal para clientes nuevos.

### `baseline/agents/finanzas-contabilidad/processes/cuenta-por-pagar.md`

- PENDIENTE: Disparador exacto (DTE o recepción).

### `baseline/agents/operaciones/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- Lecturas que la GUIA 1.6.8 agrega y que el Anexo A no lista: `hr.employees`. PENDIENTE: agregarlas al Anexo A.
- Publicación de horarios, control de marcas y checklist de apertura y cierre; el contenido del checklist es PENDIENTE con cada cliente [GUIA 1.6.8].
- PENDIENTE: Contenido del checklist de apertura y cierre del servicio [GUIA 1.6.8].
- PENDIENTE: Cómo se registra la asistencia sin biométrico (WhatsApp o Excel) [GUIA 2.2 paso 18].
- PENDIENTE: Integrantes del grupo de WhatsApp de Operaciones (propuesto en la oferta, sin confirmar).

### `baseline/agents/operaciones/skills/operaciones-apertura-cierre-servicio.md`

- PENDIENTE: Contenido del checklist con cada cliente.

### `baseline/agents/operaciones/skills/operaciones-turnos-asistencia.md`

- PENDIENTE: Medio de marcaje sin biométrico.

### `baseline/agents/operaciones/processes/turnos-y-asistencia.md`

- PENDIENTE: Periodicidad y medio de marcaje.

### `baseline/agents/compras/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- Lecturas que la GUIA 1.6.5 agrega y que el Anexo A no lista: `inv.stock_levels`, `inv.products`, `fel.documents`. PENDIENTE: agregarlas al Anexo A.
- Envío de órdenes a proveedores por {canal_proveedores} — PENDIENTE, siempre con aprobación [GUIA 1.6.5; RNF-10].
- Propuesta de pedido según mínimos y existencias; seguimiento de órdenes `draft` y `ordered`. Frecuencia: PENDIENTE con cada cliente [GUIA 1.6.5].
- PENDIENTE: Tabla de presupuestos de compra: no existe; Compras la crea en la base del cliente y la registra en la matriz [REQ 4.k brechas].
- PENDIENTE: Tabla de recepción separada de la orden: no existe; la orden y la recepción comparten `inv.purchases` [REQ 4.k brechas].
- PENDIENTE: Canal de envío de órdenes a proveedores (correo o WhatsApp) [GUIA 1.6.5].
- PENDIENTE: Quién pasa `inv.purchases.status` a `invoiced` cuando llega el DTE (la columna existe; ninguna fuente asigna el paso).
- PENDIENTE: Dónde se guardan las metas, descuentos y porcentajes de retorno de las alianzas (no hay tabla).

### `baseline/agents/compras/skills/compras-orden-de-compra.md`

- PENDIENTE: Canal de envío a proveedores.
- PENDIENTE: Presupuesto de compra: sin tabla en la línea base.

### `baseline/agents/compras/skills/compras-propuesta-pedido.md`

- PENDIENTE: Regla de cantidad sugerida (no está en las fuentes).

### `baseline/agents/compras/processes/ciclo-orden-de-compra.md`

- PENDIENTE: Canal de envío a proveedores.
- PENDIENTE: Presupuesto de compra (sin tabla).

### `baseline/agents/bancos/AGENT.md`

- PENDIENTE: Confirmar `fin.reconciliations` en Bancos (propuesta, decisión 19).
- PENDIENTE: Flujo de login y 2FA de la banca en la Opción A (decisión 14).

### `baseline/agents/bancos/skills/bancos-liquidaciones-tarjeta.md`

- PENDIENTE: Porcentaje de retención esperado por procesador (dato del cliente).

### `baseline/agents/facturacion/AGENT.md`

- PENDIENTE: Alcance futuro de FEL (solo lectura o también emisión, decisión 11).
- PENDIENTE: Flujo de 2FA/captcha del portal SAT (decisión 14).

### `baseline/agents/legal-cumplimiento/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- Alertas antes de cada vencimiento y registro de renovaciones; la anticipación de las alertas es PENDIENTE [GUIA 1.6.11].
- Migración de `legal` aplicada (PENDIENTE), bucket privado creado y al menos un documento registrado con su vencimiento [GUIA 3.3].
- PENDIENTE: Migración del esquema `legal`: no existe en erp_01 a erp_21 [REQ 4.k].
- PENDIENTE: Valores de `status` de `legal.documents` (propuesta del dueño: vigente, por vencer, vencido, en trámite; sin confirmar) [REQ 4.k].
- PENDIENTE: Anticipación de las alertas de vencimiento [GUIA 1.6.11].
- PENDIENTE: Ampliar el CHECK de `platform.tenant_modules.module` con `legal` [GUIA 1.4].

### `baseline/agents/legal-cumplimiento/skills/legal-alertas-vencimiento.md`

- PENDIENTE: Anticipación de la alerta.
- PENDIENTE: Grupo de WhatsApp de destino.

### `baseline/agents/legal-cumplimiento/skills/legal-registro-documentos.md`

- PENDIENTE: Migración de `legal`.
- PENDIENTE: Valores de `status`.

### `baseline/agents/legal-cumplimiento/processes/renovacion-de-documento.md`

- PENDIENTE: Migración de `legal`.
- PENDIENTE: Anticipación.

### `baseline/agents/marketing/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- Lecturas que la GUIA 1.6.12 agrega y que el Anexo A no lista: `core.customers`. PENDIENTE: agregarlas al Anexo A.
- Redes sociales y agencia — PENDIENTE [GUIA 1.6.12].
- PENDIENTE. Toda publicación o mensaje externo requiere aprobación `send_external_message` [GUIA 1.6.12].
- Alcance, conexiones y tablas propias definidas con el cliente — PENDIENTE [GUIA 3.3].
- PENDIENTE: no hay procesos respaldados por las fuentes para este agente.
- PENDIENTE: Tablas, conexiones, rutinas y procesos de Marketing [GUIA 4.3 #16].
- PENDIENTE: Si es `module` o `public` [GUIA 1.6.12].

### `baseline/agents/marketing/skills/marketing-publicacion-con-aprobacion.md`

- PENDIENTE: Canales, agencia y rutinas de Marketing.

### `baseline/agents/marketing/processes/README.md`

- PENDIENTE: ninguna fuente describe procesos de este agente. Se definen con el primer cliente que lo active y, si se repiten, se promueven a la línea base (ver `docs/reglas-skills.md`).

### `baseline/agents/inventario/AGENT.md`

- PENDIENTE: Horario de la rutina de consumo por cliente (en un cliente de referencia ~13:45–14:00, ver `clients/<cliente>/client.yaml`).
- PENDIENTE: El perfil actual de Inventario todavía dice que es dueño de compras; desde el 8/12/2026 es de Compras (corregir el perfil).
- PENDIENTE: Confirmar recetas en Inventario (propuesta, decisión 19).

### `baseline/agents/inventario/skills/inventario-alertas-minimos.md`

- PENDIENTE: Frecuencia por cliente; en un cliente de referencia hoy no se revisan mínimos, solo consumo (CONV-Inventario 24/11/2026).

### `baseline/agents/inventario/skills/inventario-conteo-diario.md`

- PENDIENTE: Hora de revisión por cliente.
- PENDIENTE: El aviso automático al grupo de Inventario es una promesa de la oferta; no corre hoy en un cliente de referencia.

### `baseline/agents/inventario/skills/inventario-recepcion-compra.md`

- PENDIENTE: No hay tabla de recepción separada (brecha).

### `baseline/agents/ventas/AGENT.md`

- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- {canal_prospectos}: correo o formulario de prospectos — PENDIENTE [GUIA 1.6.9].
- PENDIENTE: Frecuencia del seguimiento del embudo y de cobros vencidos (no hay horario en las fuentes).
- PENDIENTE: Canal de entrada de prospectos [GUIA 1.6.9].
- PENDIENTE: Metas de venta: no hay tabla de metas en la línea base; si se necesitan, Ventas crea la tabla en la base del cliente [REQ 4.k punto 6].
- PENDIENTE: Confirmar `core.customers` en Ventas (propuesto, decisión 19).

### `baseline/agents/ventas/skills/ventas-embudo-crm.md`

- PENDIENTE: Frecuencia.

### `baseline/interactions/handoffs.md`

- **Fuente:** Anexo A; GUIA 1.6.5 (canal PENDIENTE)

### `baseline/interactions/matrix.md`

- PENDIENTE: Forma de registrar los procesos de interacción por cliente (RF-39): en este repo se propone `clients/<cliente>/client.yaml` → `interacciones`.
- PENDIENTE: Interlocución del cliente con los agentes (decisión 17).

### `baseline/interactions/whatsapp-groups.md`

- PENDIENTE: Confirmar los grupos y sus integrantes por cliente.
- PENDIENTE: Agente que publica en cada grupo (columna de la tabla: propuesta).

### `baseline/interactions/flows/cierre-de-dia.md`

- PENDIENTE: Quién escribe en `fin.transactions` el efectivo y la tarjeta (Finanzas según Anexo A; Caja y Bancos en un cliente de referencia).
- PENDIENTE: Paso 10 (Bancos → Finanzas) es propuesta.
- PENDIENTE: Paso 12 (aviso al grupo) es propuesta de la oferta.

### `baseline/interactions/flows/compras.md`

- | 4 | Compras | Proveedor | Orden de compra | OK del dueño | `inv.purchases` en `ordered`; envío con `send_external_message` | Respaldado | Anexo A; GUIA 1.6.5 (canal PENDIENTE) |
- PENDIENTE: Canal de envío de órdenes a proveedores.
- PENDIENTE: Tabla de presupuestos de compra (brecha).
- PENDIENTE: Tabla de recepción separada (brecha).
- PENDIENTE: Quién marca `invoiced`.

### `baseline/interactions/flows/eventos-proyectos.md`

- PENDIENTE: Pasos 5, 6, 7 y 12: no hay proceso en las fuentes.
- PENDIENTE: Calendario o agenda de eventos.

### `baseline/interactions/flows/reporteria.md`

- PENDIENTE: Si el reporte diario al grupo entra en la línea base (hoy el cliente de referencia tiene lotes dos veces por semana).
- PENDIENTE: Quién dispara el lote (CEO en las conversaciones; Analítica según la memoria).
- PENDIENTE: Fórmulas de costo de insumos y % de licor.


### Integración guía administrativa y contable de Guatemala (Kit Contable GT 2026)

- **Brechas de esquema (sin migración todavía; propuestas para futuras migraciones):**
  - `acct.tax_filings` / tablas auxiliares: ampliar soporte nativo para formularios específicos de Guatemala más allá de IVA (ISO `SAT-1608` y saldos de acreditamiento ISO↔ISR, `SAT-1311`, `SAT-1361`, `SAT-1411`, `SAT-1331` retenciones ISR proveedores/empleados/no residentes, `SAT-1321` rentas de capital, Facturas Especiales `FESP`, `IUSI`, Timbres Fiscales y Circulación de Vehículos).
  - `acct.statutory_rates`: confirmar carga inicial de parámetros editables 2026–2027 (incluyendo transición de Decreto 13-2026 para deducción personal de ISR asalariados a partir del 01/01/2027 y salario mínimo CE1/CE2).
  - Esquema `hr`: tablas dedicadas para planilla electrónica IGSS por afiliado, control de prestaciones anuales (Bono 14, aguinaldo, liquidaciones/finiquitos) y Libro de Salarios MINTRAB (obligatorio con ≥10 trabajadores).
  - Esquema `fin`: tablas dedicadas para Libro de Actas de asamblea y Registro/Movimientos de Accionistas (hoy `fin.partners` cubre socios y aportes básicos).
  - Esquema `legal`: sigue pendiente la migración de `legal.documents` y `legal.document_renewals` (ya listada arriba).
- **Ítems `[por confirmar]` marcados en las fuentes (requieren verificación anual en portales oficiales o decisión del dueño):**
  - Umbral (Q2,500) y porcentaje por defecto (15%) de retención de IVA según categoría de agente de retención (Decreto 20-2006).
  - Tasa anual vigente de interés resarcitorio de la SAT (referencia editable 13%) para estimación de atrasos.
  - Porcentajes máximos de depreciación fiscal del Art. 28 Decreto 10-2012 (confirmar contra texto vigente en `portal.sat.gob.gt`).
  - Periodicidad exacta de entero de RetenIVA (quincenal vs. mensual según tipo de agente), tasa ISR en FESP según caso, fecha límite anual del Informe del Empleador MINTRAB y entrega de constancia de liquidación anual de ISR asalariados.
  - **Guía 01 (Comerciante Individual y Patente de Comercio):** el archivo fuente en Drive solo contiene el resumen (621 caracteres); falta el paso a paso extendido si se desea detallar más allá del resumen.
