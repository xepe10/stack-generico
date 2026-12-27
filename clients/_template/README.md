# Barmin — Plantilla de cliente

Se copia al repo privado del cliente (`stack-<slug>`) como `clients/<slug>/`, con el skill `baseline/ceo/skills/generar-skills-cliente.md` de Barmin CEO.

| Archivo | Para qué |
|---|---|
| `client.yaml` | Tenant, sistemas conectados (parámetros de los skills genéricos), grupos y rutas de WhatsApp, horarios, umbrales, agentes activos, interacciones, skills propios y pins. |
| `skills/_skill-template.md` | Plantilla de skill propio del cliente (`<slug>-<sistema>-<tarea>`, con `extends:`). |
| `processes/_process-template.md` | Plantilla de proceso propio del cliente. |
| `matrix.csv` | Se genera copiando `baseline/matrix/agent-tables.csv`; se le agregan las tablas propias del cliente (RF-32). |
| `agents/<agente>.md` | Notas de instancia por agente (nombre del bot, sistemas, horarios, desfases). |
| `seeds/tenant.sql.template` | Patrón de alta del tenant (dato, no migración). |
| `CHANGELOG.md` | Historial del cliente. |

Archivos que van a la **raíz del repo del cliente** (no dentro de `clients/<slug>/`):

| Archivo | Para qué |
|---|---|
| `stack.lock.yaml.template` → `stack.lock.yaml` | Fija la versión de `stack-generico` que usa el cliente. |
| `tools/check_client_repo.py`, `tools/secretscan.py` | Reglas de CI: el repo del cliente no puede modificar `baseline/` y no puede traer secretos. |
| `ci/ci.yml` → `.github/workflows/ci.yml` | Corre las dos herramientas en cada PR. |
| `SKILLS_INDEX.txt` (de la raíz de `stack-generico`) | Lista de skills genéricos de la versión fijada, para validar `extends:`. |
