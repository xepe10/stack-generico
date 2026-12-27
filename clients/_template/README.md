# Barmin — Plantilla de cliente

Se copia a una carpeta separada de la **cuenta de Grok Bot del cliente**, por ejemplo `barmin-cliente/clients/<slug>/`, con el skill `baseline/ceo/skills/generar-skills-cliente.md` de Barmin CEO. No se crea un fork ni un repositorio para el cliente. Las personalizaciones y los skills se respaldan en un bucket privado del Supabase del cliente, sin credenciales. La línea base pública `stack-generico` es de solo lectura.

| Archivo | Para qué |
|---|---|
| `client.yaml` | Tenant, sistemas conectados (parámetros de los skills genéricos), grupos y rutas de WhatsApp, horarios, umbrales, agentes activos, interacciones, skills propios y pins. |
| `skills/_skill-template.md` | Plantilla de skill propio del cliente (`<slug>-<sistema>-<tarea>`, con `extends:`). |
| `processes/_process-template.md` | Plantilla de proceso propio del cliente. |
| `matrix.csv` | Se genera copiando `baseline/matrix/agent-tables.csv`; se le agregan las tablas propias del cliente (RF-32). |
| `agents/<agente>.md` | Notas de instancia por agente (nombre del bot, sistemas, horarios, desfases). |
| `seeds/tenant.sql.template` | Patrón de alta del tenant (dato, no migración). |
| `CHANGELOG.md` | Historial del cliente. |

Archivos adicionales que se guardan en la carpeta del cliente:

| Archivo | Para qué |
|---|---|
| `stack.lock.yaml.template` → `stack.lock.yaml` | Fija la versión de `stack-generico` que usa el cliente. |

`tools/check_client_repo.py`, `tools/secretscan.py` y `ci/ci.yml` de esta plantilla se conservan solo como referencia del modelo anterior de repositorios por cliente; no son necesarios para instalar un cliente nuevo. Para revisar secretos se usa `tools/secretscan.py` de la copia de `stack-generico`, y los `extends:` se validan contra su `SKILLS_INDEX.txt`.
