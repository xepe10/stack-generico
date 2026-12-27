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

Antes del primer paso, completar `getting-started`: línea base pública obtenida automáticamente por HTTPS y Supabase conectado mediante el skill de servidor de Supabase, con `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWKS_URL` y `SUPABASE_DB_URL` guardadas como `env_secret` en la bóveda.

1. Recorrer el checklist de onboarding de la sección 6 (descubrimiento, conectores, contrato, alta, credenciales, reglas, WhatsApp, historial, corrida en paralelo, salida en vivo, seguimiento) y registrar qué está hecho y qué falta (RF-35).
2. Dar de alta el tenant en `platform.tenants` con estado `onboarding` y activar sus módulos en `platform.tenant_modules`, con el patrón de `seeds/<cliente>_tenant.sql` (RF-36).
3. Antes de activar cada agente, aplicar en silencio los módulos que necesite según `baseline/schema/README.md` (instalación progresiva). Activar los agentes por área que el cliente active y registrarlos en `platform.tenant_agents` con `agent_kind`, `allowed_modules`, `scopes` mínimos y llave propia (solo prefijo y hash en la base) (RF-37).
4. Asignar a cada agente sus tablas de escritura y de lectura según `baseline/matrix/agent-tables.csv` y dejar registrada la matriz del cliente en `clients/<cliente>/matrix.csv` (RF-38, RF-32).
5. Configurar los procesos de interacción a partir de `baseline/interactions/` y registrar los ajustes del cliente en `clients/<cliente>/client.yaml` (RF-39).
6. Validar: cada agente activado tiene alcance, tablas y procesos, y las interacciones están configuradas (RF-40). Usar el checklist final de `processes/paso-a-active.md`.
7. Pedir el visto bueno del dueño y que el operador pase el tenant de `onboarding` a `active` (RF-41).

## Reglas

- Partir de la línea base más la base propia del cliente; la divergencia es personalización esperada (4.k, 4.l).
- No escribir en `baseline/` al desplegar un cliente.
- Las escrituras en `platform` las hace hoy el operador de la plataforma (Anexo A).

## Pendientes

- PENDIENTE: Dónde se registra el checklist (RF-35).
- PENDIENTE: Agentes por defecto (RF-37).
- PENDIENTE: Criterios de validación y quién valida (RF-40).
- PENDIENTE: Quién aprueba el paso a active (RF-41).
- PENDIENTE: Si el CEO escribe en `platform` o solo propone.

## Fuentes

- REQ 4.l, RF-35 a RF-41, sección 6
- GUIA 1.1 a 1.7, 4
- ESQ seeds/<cliente>_tenant.sql, erp_01
