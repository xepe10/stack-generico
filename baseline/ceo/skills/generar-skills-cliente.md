---
name: generar-skills-cliente
description: "Genera la carpeta del cliente (client.yaml, skills y procesos propios) a partir de las respuestas del onboarding, instanciando plantillas y registrando versiones, sin modificar baseline/."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.generar_skills_cliente
catalog_area: orquestador
params: [slug, respuestas_onboarding]
sources:
  - "Instrucción del dueño del 8/12/2026 (llamada de voz): skills genéricos vs. por cliente y plantilla para el CEO"
  - "REQ 4.i, 4.j (scope tenant, RF-27), 4.k, RF-32"
  - "ESQ erp_01 (process_catalog, tenant_process_pins), erp_12 (get_process)"
---

# generar-skills-cliente

Genera la carpeta del cliente (client.yaml, skills y procesos propios) a partir de las respuestas del onboarding, instanciando plantillas y registrando versiones, sin modificar baseline/.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{slug}`
- `{respuestas_onboarding}`

## Pasos

1. Trabajar en el repo del cliente `stack-<slug>` (privado; crearlo si no existe). Crear la rama `cliente/<slug>/onboarding`, copiar `clients/_template/` de `stack-generico` a `clients/<slug>/` y copiar a la raíz `stack.lock.yaml` (desde `stack.lock.yaml.template`, con la versión del genérico que se despliega), `SKILLS_INDEX.txt` de esa misma versión, `tools/check_client_repo.py`, `tools/secretscan.py` y `.github/workflows/ci.yml` (desde `clients/_template/ci/ci.yml`). No tocar nada fuera de `clients/<slug>/`, la documentación y esos archivos del cliente; nunca copiar `baseline/`.
2. Rellenar `clients/<slug>/client.yaml` con las respuestas del onboarding: tenant (slug, nombre, NIT si lo dio, `tenant_id` cuando exista), sistemas conectados (pasos 5, 7, 8, 12, 13, 14, 18), grupos de WhatsApp (paso 5 y la estructura recomendada), horarios y umbrales (paso 19) y agentes activos (criterio de «listo»). Lo que no se tenga queda como `PENDIENTE`.
3. Para cada sistema conectado, revisar qué skills genéricos de `baseline/` tienen parámetros (`{pos}`, `{banco}`, `{sistema_inventario}`, `{certificador_fel}`, `{gateway_whatsapp}`, `{app_finanzas}`). Si la operación del cliente cabe en el skill genérico con solo llenar parámetros, NO crear skill: el valor va en `client.yaml`.
4. Si el cliente tiene pasos propios de su sistema (pantallas, rutas, reglas de fecha, cuentas, horarios), instanciar `clients/<slug>/skills/_skill-template.md` como `<slug>-<sistema>-<tarea>.md`, con `extends: <skill-genérico>` y `mode: extend` o `override`.
5. Para procesos propios del cliente, instanciar `clients/<slug>/processes/_process-template.md`.
6. Copiar la matriz agente-tablas de la línea base a `clients/<slug>/matrix.csv` y agregar las tablas nuevas que el cliente necesite, con su agente dueño (RF-32).
7. Correr `python3 tools/check_client_repo.py` y `python3 tools/secretscan.py .` en el repo del cliente y abrir el PR. El repo del cliente no puede contener ni tocar `baseline/`.
8. Después del merge, registrar cada skill o proceso del cliente en `platform.process_catalog` con `scope = tenant`, su `tenant_id`, `process_key` = nombre del skill y `version` = versión del archivo; si el cliente debe congelar un proceso genérico, registrar la versión en `platform.tenant_process_pins`.
9. Anotar en `clients/<slug>/CHANGELOG.md` qué se creó y con qué respuestas del onboarding.

## Reglas

- Nunca modificar `baseline/` ni copiarlo al repo del cliente. Una mejora genérica se propone por la vía de promoción (`docs/reglas-skills.md`).
- No copiar credenciales a ningún archivo: solo referencias a la bóveda.
- No inventar: lo que el cliente no dio queda como `PENDIENTE`.

## Pendientes

- PENDIENTE: El CHECK de `platform.process_catalog.area` solo acepta caja, inventario, bancos, facturacion, analitica, mensajeria, planilla, contabilidad, orquestador y extension; las áreas nuevas usan `extension` hasta ampliarlo.
- PENDIENTE: Quién registra en `platform.process_catalog` (hoy la tabla es del operador de la plataforma).
- PENDIENTE: Herramienta que publica el contenido del repo en `platform.process_catalog` (no existe).

## Fuentes

- Instrucción del dueño del 8/12/2026 (llamada de voz): skills genéricos vs. por cliente y plantilla para el CEO
- REQ 4.i, 4.j (scope tenant, RF-27), 4.k, RF-32
- ESQ erp_01 (process_catalog, tenant_process_pins), erp_12 (get_process)
