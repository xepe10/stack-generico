# Barmin — Reglas: skills de la línea base y skills de cliente

- **Versión:** v0.3.0. Desde la instrucción del dueño del 26/12/2026, la línea base es un repositorio público de solo lectura y las personalizaciones de cada cliente viven en su propia cuenta de Grok Bot, con respaldo en su Supabase (ver `CHANGELOG.md`).
- **Fuente:** instrucción del dueño del producto del 8/12/2026 (llamada de voz), REQ 4.i (catálogo central, `canary`/`stable`), 4.j (procesos privados `scope: tenant`, regla de productización, sin forks) y 4.k (línea base genérica + base propia por cliente).

## 1. Dos tipos de skill

| | Genérico (línea base) | De cliente | `<cliente>-<sistema>-<tarea>` | `acme-pos-cierre-foto`, `acme-banco-liq-pos` |
|---|---|---|
| Dónde vive | Este repo (`stack-generico`): `baseline/ceo/skills/` y `baseline/agents/<agente>/skills/` | **La cuenta de Grok Bot del cliente**: `barmin-cliente/clients/<cliente>/skills/`, con respaldo en su Supabase |
| Se versiona | Centralmente, con el tag de este repo (`vX.Y.Z`) | Con el cliente (`clients/<cliente>/CHANGELOG.md`) |
| Se replica | A todos los clientes | Nunca; no se sube a este repo (ni a `baseline/`) |
| Nombra sistemas o datos | No. Usa parámetros: `{pos}`, `{banco}`, `{sistema_inventario}`, `{certificador_fel}`, `{gateway_whatsapp}`, `{app_finanzas}`, `{biometrico}`, `{almacen_archivos}` | Sí: pantallas, rutas, cuentas, horarios y reglas del sistema concreto |
| En `platform.process_catalog` | `scope = core`, `tenant_id` NULL | `scope = tenant`, con `tenant_id` |
| Lo carga el agente con | `platform.get_process(process_key)` según el canal del tenant | `platform.get_process(process_key)`: el de cliente gana si existe |

## 2. Criterios para decidir dónde va un skill

Va en **`baseline/`** si se cumplen las tres:
1. Describe *cómo* se hace un proceso del área, sin depender de un sistema concreto (REQ 4.i: «la versión define cómo se hace; la configuración define con qué valores»).
2. Lo que cambia entre clientes cabe en parámetros de `client.yaml` / `platform.tenant_configs` (horarios, umbrales, cuentas, destinatarios) (RNF-21).
3. Está respaldado por una fuente de la línea base (REQ, GUIA, esquema) o ya se repitió en 2 o 3 clientes (regla de productización, 4.j).

Va en **`barmin-cliente/clients/<cliente>/skills/` de la cuenta de Grok Bot del cliente** si se cumple alguna:
- Nombra un sistema, pantalla, ruta, cuenta, grupo o persona de ese cliente (por ejemplo el nombre del POS, del sistema de inventario, del banco o del gateway de WhatsApp).
- Tiene una regla de negocio que solo ese cliente aplica (por ejemplo una regla de fecha propia del negocio).
- Es un proceso privado de ese cliente (capa 1 de la 4.j).

Si una parte es genérica y otra del cliente: el genérico va en `baseline/` con parámetros y el de cliente lo **extiende**.

## 3. Convención de nombres

| Tipo | Patrón | Ejemplos |
|---|---|---|
| Genérico | `<agente>-<tarea>` (agente en minúsculas, sin sistema) | `inventario-conteo-diario`, `caja-cierre-turno`, `bancos-conciliacion-diaria` |
| Genérico del CEO | `ceo-<tarea>` (excepciones pedidas: `generar-skills-cliente` y `getting-started`) | `ceo-desplegar-cliente` |
| De cliente | `<cliente>-<sistema>-<tarea>` | `acme-pos-cierre-foto`, `acme-banco-liq-pos` |
| Proceso de cliente | `<tarea>-<cliente>` en `clients/<cliente>/processes/` | `cierre-de-dia-acme` |

`process_key` = nombre del archivo sin `.md`. El área de `platform.process_catalog` sale del agente (`catalog_area`); las áreas que el CHECK todavía no tiene usan `extension` (PENDIENTE: ampliar el CHECK).

## 4. Cómo un skill de cliente extiende o sobreescribe uno genérico

Frontmatter obligatorio del skill de cliente:

```yaml
name: acme-inventario-consumo-kardex
scope: client
client: acme
agent: inventario
extends: inventario-consumo-diario    # o none si es un proceso privado sin genérico
mode: extend                          # extend | override
overrides: []                         # con override: números de paso del genérico que reemplaza
version: v0.1.0
```

- **`mode: extend`** (por defecto): el agente carga el genérico y después el de cliente; los pasos del cliente concretan los del genérico (qué pantalla, qué filtro, qué cuenta). Las reglas del genérico siguen vigentes.
- **`mode: override`**: el skill de cliente reemplaza solo los pasos listados en `overrides`. Las reglas del genérico (no inventar, aprobaciones, credenciales) nunca se pueden sobreescribir.
- Un skill de cliente no puede extender otro skill de cliente.
- En la base: el de cliente se registra con `scope = tenant`; `platform.get_process` devuelve primero la versión de tenant (ver `erp_12_functions_rls.sql`). PENDIENTE: `get_process` hoy devuelve un solo contenido; para `extend`, el agente debe cargar también el genérico (`process_key` del `extends`). Definir si se agrega esa composición en la función.

## 5. Cómo se promueve un skill de cliente a genérico

1. **Señal:** el mismo skill aparece en 2 o 3 clientes, o el dueño del producto decide que es parte del producto (regla de productización, 4.j).
2. **Rama en este repo:** `promocion/<skill-generico>` desde `main`.
3. **Generalizar:** quitar nombres de sistemas y datos del cliente y convertirlos en parámetros; agregar los parámetros a `clients/_template/client.yaml`.
4. **PR a `baseline/`** con: el skill genérico nuevo o la versión nueva del existente, la fuente que lo respalda, la entrada del `CHANGELOG.md` y, si rompe compatibilidad, subir la versión mayor (`v2.0`, RNF-22).
5. **Revisión:** la aprueba el responsable de la línea base (`.github/CODEOWNERS`, PENDIENTE). El CI corre `tools/check_generico.py` (los skills de `baseline/` no pueden nombrar sistemas de cliente ni traer secretos).
6. **Liberación:** tag del repo, publicación en `platform.process_catalog` (`scope = core`), `canary` (clientes de prueba) y luego `stable` (`baseline/ceo/processes/liberacion-de-version.md`).
7. **Limpieza por cliente:** en la cuenta de Grok Bot de cada cliente, subir el pin de `stack.lock.yaml` y cambiar el skill de cliente a `extends:` del nuevo genérico, o borrarlo si ya no aporta nada.

## 6. Regla de CI

**En este repo (`stack-generico`):**
- No puede haber carpetas de cliente (solo `clients/_template/`): cada cliente vive en su propia cuenta de Grok Bot.
- Los skills de `baseline/` deben tener `scope: baseline` y no pueden nombrar sistemas ni datos de un cliente (lista en la variable de repositorio `NOMBRES_CLIENTE`, separada por comas) fuera de su sección de fuentes.
- No puede haber secretos (llaves, tokens, contraseñas) en ningún archivo.
- Implementación: `tools/check_generico.py` + `.github/workflows/ci.yml`.

**En la cuenta de Grok Bot de cada cliente:**
- `stack-generico` se obtiene automáticamente por HTTPS público y no se modifica. No se crea un fork ni un repositorio por cliente.
- `stack.lock.yaml` fija la versión de la línea base; los `extends:` se validan contra el `SKILLS_INDEX.txt` de esa versión.
- Los skills de cliente deben tener `scope: client`, `client`, nombre con prefijo del cliente y `extends:` válido.
- Antes de guardar o respaldar en el Supabase del cliente, revisar que no haya secretos con `tools/secretscan.py`.

## 7. Skills genéricos que salieron de skills de un cliente

El mapa «antes mezclado → genérico + de cliente» de cada cliente se guarda en la cuenta de Grok Bot de ese cliente (`docs/reclasificacion.md`). Los skills genéricos resultantes son: `caja-cierre-turno`, `ceo-chequeo-respaldo-pos`, `inventario-consumo-diario`, `inventario-conteo-diario`, `bancos-conciliacion-diaria`, `bancos-liquidaciones-tarjeta`, `facturacion-ingesta-dte`, `whatsapp-ruteo-mensajes`, `whatsapp-monitoreo-vinculacion`, `analitica-lote-periodico`.
