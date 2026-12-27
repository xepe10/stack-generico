# Despliegue de un cliente nuevo (RF-35 a RF-41)

- **Agente dueño:** CEO (orquestador) (`ceo`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `ceo-desplegar-cliente`, `generar-skills-cliente`

## Disparador

Contrato de servicio y de tratamiento de datos firmado con un cliente nuevo.

## Entradas

- Línea base vigente (`VERSION`)
- Respuestas del onboarding
- Plantillas exportables de bots

## Pasos

1. Preparar la cuenta dedicada de Grok Bot del cliente desde las plantillas exportables (Opción A), con bóveda propia [GUIA 1.2]. Barmin CEO sigue `getting-started`: obtiene automáticamente la línea base pública por HTTPS y conecta Supabase mediante el skill de servidor de Supabase con las cinco variables guardadas en la bóveda.
2. Fuente de datos: base dedicada de Supabase del cliente. Al guardar las credenciales, Barmin CEO crea automáticamente solo `erp_01_platform_base.sql` y verifica el resultado. Los módulos `erp_02` a `erp_21` se agregan en silencio cuando el cliente activa cada área, según [la instalación progresiva](../../schema/README.md#instalación-progresiva).
3. Alta del tenant (`onboarding`) y módulos (RF-36) [GUIA 1.4].
4. Seeds de Guatemala en orden: tasas, ejercicio, conceptos de planilla, tipos de ausencia, reglas del CRM [GUIA 1.5].
5. Hacer el inventario de sistemas y accesos de [`getting-started`](../skills/getting-started.md#inventario-de-sistemas-y-accesos).
6. Onboarding interactivo de 19 pasos (`onboarding-19-pasos.md`). Durante el inventario y el onboarding, crear cada bot real con `CreateAgent` en el mismo turno en que su área tenga los datos mínimos y el acceso, después de aplicar en silencio sus módulos, y registrarlo en `platform.tenant_agents` según [la creación progresiva de agentes](../skills/ceo-desplegar-cliente.md#creación-progresiva-de-agentes). Orden recomendado: **WhatsApp → Caja/POS → Inventario → Facturación → Bancos → Analítica → el resto**. No crear agentes para áreas que el cliente no usa. Mantener las rutinas programadas inactivas hasta su criterio de «listo» (RF-37) [GUIA 1.6].
7. Asignar tablas por agente y registrar la matriz del cliente (RF-38).
8. Configurar interacciones desde `baseline/interactions/` (RF-39).
9. Generar skills y procesos del cliente (`generar-skills-cliente`).
10. Validar (RF-40) y pasar a active (RF-41) con `paso-a-active.md`.

## Salidas

- Tenant en `active`
- `barmin-cliente/clients/<slug>/` en la cuenta de Grok Bot del cliente, con su `client.yaml` y `stack.lock.yaml` que fija la versión de la línea base, y su respaldo en el Supabase del cliente
- Agentes activos con rutinas

## Tablas

- `platform.tenants`
- `platform.tenant_modules`
- `platform.branches`
- `platform.tenant_agents`
- `platform.tenant_configs`
- `platform.connectors`

## A quién entrega

- Operador de la plataforma: escrituras en `platform`, salvo los registros del onboarding que Barmin CEO hace en su nombre para guardar los sistemas y crear los agentes
- Cada agente de área: su activación

## Escalación

- Un paso bloqueado por falta de dato → `missing_data` y seguir con lo que no dependa de él.
- Un conector en `needs_human` → avisar al operador y al dueño (RF-14).

## Pendientes

- PENDIENTE: Permiso del CEO en `platform`.

## Fuentes

- REQ 4.l, RF-35 a RF-41, sección 6
- GUIA 1.1 a 1.7
