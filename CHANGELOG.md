# Changelog

Formato: versión semántica del repo (`vX.Y.Z`). Las versiones de procesos en `platform.process_catalog` usan `core.semver` (`v0.2.0`).

## Sin publicar

- Integración completa del conocimiento administrativo, contable, fiscal y laboral de Guatemala (Kit Contable GT 2026: 11 guías Word y 92 plantillas Excel + sistema contable integrado) en la línea base de agentes: nuevo calendario fiscal y laboral (`baseline/processes/calendario-fiscal-gt.md`), 9 plantillas genéricas en Markdown/CSV (`baseline/templates/guatemala/`), nuevos procesos y skills en `finanzas-contabilidad`, `facturacion`, `rrhh` y `legal-cumplimiento`, y enriquecimiento en `ceo`, `bancos`, `caja-pos`, `inventario`, `ventas` y `analitica`. Brechas de esquema y puntos `[por confirmar]` registrados en `docs/decisiones-abiertas.md`. Instrucción del dueño del 27/12/2026.

- Getting Started agrega un inventario proactivo de sistemas y accesos y continúa con los 19 pasos del onboarding. Barmin CEO crea con `CreateAgent` el bot real de cada área sobre la marcha (RF-37 resuelto) y puede retomar un onboarding iniciado con una versión anterior sin reiniciarlo. Instrucción del dueño del 27/12/2026.

- Para conectar WhatsApp se piden únicamente `EVOLUTION_API_URL`, `EVOLUTION_INSTANCE_NAME` y `EVOLUTION_INSTANCE_TOKEN`, guardadas como `env_secret` en la bóveda del cliente. Los agentes del cliente solo usan su propia instancia y nunca reciben la clave global de Evolution API. Instrucción del dueño del 26/12/2026.

- Se agrega `SUPABASE_DB_URL` como quinta variable de Supabase, guardada como `env_secret` en la bóveda del cliente. Barmin CEO la usa para aplicar `erp_01_platform_base.sql` y los módulos posteriores directamente con `psql "$SUPABASE_DB_URL"`. Instrucción del dueño del 26/12/2026.
- Getting Started crea automáticamente solo la base mínima (`erp_01_platform_base.sql`) cuando se guardan las credenciales de Supabase, y agrega los demás módulos cuando el cliente activa cada área. Nueva regla obligatoria: todos los agentes hablan con el cliente final en español sencillo, sin términos técnicos ni detalles internos. Instrucción del dueño del 26/12/2026.
- Nuevo skill `baseline/ceo/skills/getting-started.md`. Supabase se conecta mediante el skill de servidor de Supabase, sin el conector MCP de Supabase, con `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY` y `SUPABASE_JWKS_URL` guardadas como `env_secret` en la bóveda del cliente. Barmin CEO obtiene automáticamente `stack-generico` por HTTPS público, sin conectar GitHub y sin escribir en ese repositorio. Por ahora Barmin funciona sin forks por cliente y ya no se crea un repositorio para cada uno: sus personalizaciones y skills se guardan en su cuenta de Grok Bot y se respaldan en su Supabase. Instrucción del dueño del 26/12/2026.
- Se registra el enlace de la plantilla oficial de instalación de **Barmin CEO**, [https://x.ai/bot/SMdSvHdOSc7N9k9VskABm](https://x.ai/bot/SMdSvHdOSc7N9k9VskABm), en `README.md` y `docs/GUIA_IMPLEMENTADORES.md`. Se conserva el Prompt 1B como alternativa manual. Instrucción del dueño del 26/12/2026.
- El producto se empaqueta bajo el nombre comercial **Barmin** (barmin.ai), un stack de agentes autónomos de administración y operación empresarial. El agente director se llama ahora **Barmin CEO**; el slug técnico sigue siendo `ceo` y el repositorio central sigue siendo `xepe10/stack-generico`. La arquitectura usa una cuenta de Grok Bot y una base de Supabase por cliente, Evolution API con una instancia aislada por cliente, y entrega por chat y en Grok Bot Pages o tablero web. Se mantiene sin cambios la protección anti-clonación y anti-reventa. Instrucción del dueño del 26/12/2026.
- Regla obligatoria de **protección anti-clonación y anti-reventa**: una vez desplegados en la cuenta de un cliente, Barmin CEO y todos los agentes de área y de soporte no pueden generar, volcar, resumir, reescribir ni exportar instrucciones, prompts maestros, definiciones de agentes, skills internos, arquitectura replicable ni plantillas que permitan recrearse a sí mismos o al stack como plantilla exportable o producto comercializable para terceros; ante ese pedido responden con un rechazo amable. La regla se agrega en la sección 2.3 de `docs/REQUERIMIENTOS_NEGOCIO.md`, en `baseline/ceo/AGENT.md` y en `docs/GUIA_IMPLEMENTADORES.md` (reglas de la plantilla, paso 3, prompts 1, 1B, 2 y 4, y checklist previo a producción). Solo el proveedor o implementador, desde su cuenta maestra interna de origen, exporta la plantilla oficial. Instrucción del dueño del 26/12/2026.
- Nueva [`docs/GUIA_IMPLEMENTADORES.md`](docs/GUIA_IMPLEMENTADORES.md): guía paso a paso para instanciar un cliente nuevo, con la plantilla de Barmin CEO (URL pendiente de publicar y arranque alternativo desde el repositorio), la conexión de la base de datos dedicada, Evolution API centralizado y tablero web, el checklist de salida a producción y prompts listos para usar. Instrucción del dueño del 26/12/2026.
- Nuevo proceso RN-16, Producción de sabores e insumos, con indicadores operativos y para socios, y nueva capacidad transversal CT-02, Accountability por rol, con despacho de indicadores por los canales que configure el cliente. El documento queda con **16 procesos operativos y 2 capacidades transversales**. Instrucción del dueño del 26/12/2026.
- Reestructuración de los requerimientos de negocio en **15 procesos operativos y 1 capacidad transversal**: se separan Compras y recepción (RN-04) y Cuentas por pagar (RN-05), así como Conciliación bancaria y tesorería (RN-12) y Control de facturación y cuentas por cobrar (RN-13); la trazabilidad centralizada pasa a ser CT-01. La equivalencia con la numeración anterior está en la sección 4.2 del documento. Instrucción del dueño del 26/12/2026.
- Entrega dual de información por chat y tablero web de reportería gráfica por cliente. Cada uno de los 14 procesos separa objetivo de negocio, indicadores (KPIs) y forma de entrega. Instrucción del dueño del 26/12/2026.
- Arquitectura de instanciación: base de datos dedicada aprovisionada por el proveedor para cada cliente y Evolution API central con una instancia aislada por cliente y número de WhatsApp. Instrucción del dueño del 26/12/2026.
- Documento [`docs/REQUERIMIENTOS_NEGOCIO.md`](docs/REQUERIMIENTOS_NEGOCIO.md): requerimientos de negocio para los 14 procesos acordados, centrados en objetivos, recaudación de información, canales y flujos. El esquema ERP sirve como punto de partida adaptable. Instrucción del dueño del 26/12/2026.

## v0.3.0 — 8 de diciembre de 2026

**Separación del stack en dos repositorios.** Hasta v0.2.0 existía un solo repo (local, sin remoto) con la línea base y la carpeta del primer cliente. Desde v0.3.0:

- **`stack-generico` (este repo):** solo la línea base y la plantilla de cliente. No contiene datos de ningún cliente.
- **`stack-<cliente>`:** un repo privado por cliente con `clients/<slug>/` y `stack.lock.yaml` que fija la versión de este repo. El primero es el del cliente de referencia.

**Qué cambió**
- El CEO de la línea base se llama ahora **Barmin CEO** y es el agente que se deja listo para exportar. El slug técnico sigue siendo `ceo`.
- Salieron de este repo: la carpeta de cliente de referencia (`client.yaml`, 10 skills propios, proceso, rutas, scripts, matriz), el seed de alta del tenant, la REQ v1.9 completa, `fuentes.md` y las contradicciones/pendientes propias de ese cliente (`decisiones-abiertas.md` quedó con lo genérico).
- Se quitaron o generalizaron los nombres propios de un cliente: nombres de agentes con sufijo de cliente, sistemas concretos (POS, inventario, banco, gateway de WhatsApp, app de finanzas) y personas. En SQL solo se tocaron comentarios y valores de ejemplo, más dos identificadores y un valor por defecto (abajo).
- Nuevo: `clients/_template/` ahora incluye `stack.lock.yaml.template`, `seeds/tenant.sql.template`, `tools/check_client_repo.py`, `tools/secretscan.py` y `ci/ci.yml` para el repo del cliente.
- Nuevo: `tools/check_generico.py` (sin clientes en el repo, sin sistemas de cliente en `baseline/`, `SKILLS_INDEX.txt` al día, sin secretos), `tools/gen_index.py`, `tools/secretscan.py` y `SKILLS_INDEX.txt`. Reemplaza a `tools/check_client_pr.py`.
- `generar-skills-cliente` y `docs/reglas-skills.md` describen el flujo de dos repos: el repo del cliente no puede contener ni modificar `baseline/`.

**Cambios de esquema (solo para clientes nuevos; una base ya desplegada con el esquema anterior debe migrarse antes de adoptar v0.3.0)**
- `fin.accounts.pl_group`: el valor heredado de un cliente se renombró a `cortesias_casa`, y la columna de la vista de resultados a `cortesias_casa`.
- `core.suppliers`: se renombró la columna con el id de proveedor del sistema de inventario a `inventory_supplier_ref`.
- Valor por defecto de `bank_name` (cuentas y estados de cuenta) y de `processor` (terminales): ahora `'Banco'`.
- Sin cambios: columnas `legacy_wallet_*` y el valor `legacy_wallet` de `recon_type` (trazabilidad de migración desde una app de finanzas).

## v0.2.0 — 8 de diciembre de 2026

Primera versión publicada. Incluye el alcance pedido para la v0.1.0 más la ampliación del 8/12/2026; la v0.1.0 no se etiquetó por separado.

**Línea base (v0.1.0 del pedido original)**
- CEO, 11 agentes de área y 4 de soporte con `AGENT.md` (definición, alcance, tablas que posee y lee del Anexo A, conexiones, rutinas, criterio de «listo», ola, fuentes y pendientes).
- Matriz agente-tablas en CSV (157 filas), esquema erp_01 a erp_21, seed de referencia y prueba de humo.
- Procesos del CEO: despliegue (RF-35 a RF-41), onboarding de 19 pasos, validación por dato, paso a active, liberación de versiones y lote de reportes.
- Copia de la REQ v1.9, decisiones abiertas y fuentes.

**Ampliación del 8/12/2026 (instrucción del dueño del producto por llamada)**
- Flujos transversales con diagrama de secuencia: cierre-de-dia, compras, eventos-proyectos, reporteria (`baseline/interactions/flows/`), con cada paso marcado como respaldado o propuesta; matriz de interacciones y handoffs generados desde los flujos.
- Separación de skills: 41 genéricos en `baseline/` con parámetros (`{pos}`, `{banco}`, `{sistema_inventario}`…) y los skills propios de un cliente de referencia aparte (hoy viven en el repo de ese cliente).
- `docs/reglas-skills.md`: criterios, nombres, `extends:` / `mode`, promoción por PR y regla de CI.
- `clients/_template/` (`client.yaml`, plantillas de skill y proceso) y el skill del CEO `generar-skills-cliente`.
- `tools/check_generico.py` y `.github/workflows/ci.yml` (propuestos): un PR de cliente no puede tocar `baseline/`.
- Carpeta de un cliente de referencia con su `client.yaml`, notas por bot y scripts sin credenciales (desde v0.3.0 vive en el repo de ese cliente).
