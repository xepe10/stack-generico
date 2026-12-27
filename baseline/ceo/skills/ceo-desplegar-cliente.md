---
name: ceo-desplegar-cliente
description: "Despliega el stack en un cliente nuevo en los siete pasos de la 4.l (RF-35 a RF-41): checklist, alta del tenant, agentes, tablas, interacciones, validación y paso a active."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.despliegue_cliente
catalog_area: orquestador
params: [slug, trade_name, modulos_contratados, agentes_activos]
sources:
  - "REQ 4.l, RF-35 a RF-41, sección 6"
  - "GUIA 1.1 a 1.7, 4"
  - "ESQ seeds/<cliente>_tenant.sql, erp_01"
---

# ceo-desplegar-cliente

Despliega el stack en un cliente nuevo en los siete pasos de la 4.l (RF-35 a RF-41): checklist, alta del tenant, agentes, tablas, interacciones, validación y paso a active.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{slug}`
- `{trade_name}`
- `{modulos_contratados}`
- `{agentes_activos}`

## Pasos

Antes del primer paso, completar los pasos 1 a 4 de `getting-started`: línea base pública obtenida automáticamente por HTTPS y Supabase conectado mediante el skill de servidor de Supabase, con `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWKS_URL` y `SUPABASE_DB_URL` guardadas como `env_secret` en la bóveda.

1. Recorrer el checklist de onboarding de la sección 6 (descubrimiento, conectores, contrato, alta, credenciales, reglas, WhatsApp, historial, corrida en paralelo, salida en vivo, seguimiento) y registrar qué está hecho y qué falta (RF-35).
2. Dar de alta el tenant en `platform.tenants` con estado `onboarding`, si todavía no existe, y activar en `platform.tenant_modules` solo los módulos de cada área cuando se cree su agente, con el patrón de `seeds/<cliente>_tenant.sql` (RF-36).
3. Crear cada agente de forma progresiva durante el onboarding, siguiendo la sección [Creación progresiva de agentes](#creación-progresiva-de-agentes). Registrar los agentes en `platform.tenant_agents` con `agent_kind`, `allowed_modules`, `scopes` mínimos y llave propia (solo prefijo y hash en la base) (RF-37).
4. Asignar a cada agente sus tablas de escritura y de lectura según `baseline/matrix/agent-tables.csv` y dejar registrada la matriz del cliente en `clients/<cliente>/matrix.csv` (RF-38, RF-32).
5. Configurar los procesos de interacción a partir de `baseline/interactions/` y registrar los ajustes del cliente en `clients/<cliente>/client.yaml` (RF-39).
6. Validar: cada agente activado tiene alcance, tablas y procesos, y las interacciones están configuradas (RF-40). Usar el checklist final de `processes/paso-a-active.md`.
7. Pedir el visto bueno del dueño y que el operador pase el tenant de `onboarding` a `active` (RF-41).

## Creación progresiva de agentes

**Resuelto (27/12/2026), RF-37.** Barmin CEO crea los agentes **sobre la marcha**, no al final del onboarding. Se crea un agente real de Grok Bot para cada área que el cliente usa y quiere delegar. **No se crean agentes para áreas que el cliente no usa** o que no quiere incluir.

Orden recomendado: **WhatsApp → Caja/POS → Inventario → Facturación → Bancos → Analítica → el resto (Compras, Finanzas y Contabilidad, RRHH, Operaciones, Ventas, Proyectos, Marketing, Mantenimiento, Legal y Cumplimiento)**. Si un área todavía no tiene lo mínimo, seguir con las demás y volver a ella cuando llegue el dato. Un área pendiente no bloquea a las otras.

Un área queda lista para crear su agente cuando tiene los datos mínimos y el acceso (o un archivo exportado) que la desbloquean, según la columna «Agente que desbloquea» de [`onboarding-19-pasos.md`](../processes/onboarding-19-pasos.md). Si el inventario de sistemas de `getting-started` ya dio ese mínimo, crearlo en ese momento, sin esperar a llegar al paso correspondiente de los 19.

| Agente | Carpeta | Mínimo para crearlo |
|---|---|---|
| WhatsApp | `whatsapp` | Paso 5: las tres variables de su instancia de Evolution API guardadas y verificadas |
| Caja | `caja-pos` | Pasos 3 y 12: sistema de caja o forma de registrar ventas, con acceso o reporte de ventas. Si no se conocen las sucursales, usar la sucursal única por defecto |
| Inventario | `inventario` | Paso 14: sistema o forma de llevar el inventario, con acceso o archivo de productos o existencias |
| Facturación | `facturacion` | Pasos 2 y 13: proveedor de facturación electrónica, con acceso o facturas, y los datos fiscales disponibles |
| Bancos | `bancos` | Paso 8: banco y acceso de consulta o estado de cuenta |
| Analítica | `analitica` | Pasos 7 y 19: historial disponible o al menos un área activa con datos |
| Resto | `baseline/agents/<área>/` | Los datos mínimos y el acceso del paso que desbloquea esa área en `onboarding-19-pasos.md` |

En **el mismo turno** en que el área queda lista, Barmin CEO hace todo lo siguiente antes de continuar con la siguiente pregunta:

1. Si el negocio todavía no existe en `platform.tenants`, darlo de alta con estado `onboarding` usando el nombre que dio el cliente y un `slug` derivado de ese nombre. Comprobar en la cuenta de Grok Bot del cliente y en `platform.tenant_agents` si el agente de esa área ya existe. Si existe, reutilizarlo y completar lo que le falte; no crear duplicados. Una fila en la base de datos no significa que el bot exista.
2. Aplicar en silencio los módulos del área y sus dependencias, si faltan, con `psql "$SUPABASE_DB_URL"`, según [la instalación progresiva](../../schema/README.md#instalación-progresiva).
3. Preparar en la carpeta del cliente (`barmin-cliente/clients/<slug>/`) una copia de `baseline/agents/<área>/AGENT.md`, con los parámetros del cliente completos a partir de `client.yaml`, siguiendo `generar-skills-cliente` sin sobrescribir la configuración existente. Los datos que aún no se conocen quedan como `PENDIENTE`.
4. **Crear el bot real en la cuenta de Grok Bot del cliente con la herramienta `CreateAgent`.** Nombre: el área seguida del nombre del negocio, por ejemplo «Caja <Negocio>». Descripción e instrucciones: la copia de `AGENT.md` adaptada al cliente. Incluir las instrucciones de conexión (solo referencias a la bóveda), la regla de hablar con el cliente sin términos técnicos y la regla obligatoria de protección anti-clonación y anti-reventa de `baseline/ceo/AGENT.md`. El agente de WhatsApp recibe únicamente las referencias a `EVOLUTION_API_URL`, `EVOLUTION_INSTANCE_NAME` y `EVOLUTION_INSTANCE_TOKEN` y la restricción a su propia instancia.
5. Registrarlo en `platform.tenant_agents` con el nombre del bot, el `agent_kind` de su `AGENT.md`, los módulos y permisos mínimos según `baseline/matrix/agent-tables.csv`, y una llave propia generada internamente: guardar solo el prefijo único y el hash en la base, y la llave en la bóveda del cliente. Guardar el identificador del bot creado en `grok_account_ref` si está disponible, y anotarlo en `agentes_creados` de `client.yaml`. Si ya existía una fila para esa área, actualizarla.
6. Entregarle sus skills y procesos de `baseline/agents/<área>/skills/` y `baseline/agents/<área>/processes/`, adaptados al cliente, y configurarle sus tablas e interacciones. Guardar y respaldar la configuración del cliente sin credenciales.
7. Comprobar que el bot existe y tiene sus instrucciones. Solo entonces decirle al cliente, en una sola frase sencilla: **«Listo, ya tenés a tu encargado de Caja trabajando.»** (adaptar el área).

Si falla la migración, la creación del bot o su registro, no decirle al cliente que quedó listo. Resolverlo internamente o escalarlo al proveedor y reintentar conservando lo que sí se creó. Las rutinas programadas siguen inactivas hasta que el agente cumpla su criterio de «listo» y se apruebe la salida a producción; el bot ya creado puede recibir información y ayudar en la conversación. No esperar al final de los 19 pasos, al Prompt 2 ni al paso final a `active` para crear los bots.

## Reglas

- Partir de la línea base más la base propia del cliente; la divergencia es personalización esperada (4.k, 4.l).
- No escribir en `baseline/` al desplegar un cliente.
- Las escrituras en `platform` las hace hoy el operador de la plataforma (Anexo A). Durante el onboarding, Barmin CEO registra por sí mismo, en nombre del proveedor y solo en la base de este cliente, el alta del negocio, los conectores, la configuración y los agentes necesarios para este flujo, mediante el skill de servidor de Supabase o `psql "$SUPABASE_DB_URL"`. No espera al operador para crear los agentes.

## Pendientes

- PENDIENTE: Dónde se registra el checklist (RF-35).
- PENDIENTE: Criterios de validación y quién valida (RF-40).
- PENDIENTE: Quién aprueba el paso a active (RF-41).
- PENDIENTE: Si el CEO escribe en `platform` o solo propone.

## Fuentes

- REQ 4.l, RF-35 a RF-41, sección 6
- GUIA 1.1 a 1.7, 4
- ESQ seeds/<cliente>_tenant.sql, erp_01
