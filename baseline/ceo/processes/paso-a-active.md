# Checklist final y paso de onboarding a active

- **Agente dueño:** CEO (orquestador) (`ceo`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)

## Disparador

Todos los agentes contratados cumplen su criterio de «listo» y terminó la corrida en paralelo.

## Entradas

- Checklist de 16 puntos

## Pasos

1. Confirmar el checklist completo.
2. Pedir al dueño el visto bueno por WhatsApp.
3. El operador cambia `platform.tenants.status` de `onboarding` a `active`.
4. Dejar las hojas como solo lectura; activar reportes y aprobaciones.
5. Tras el primer ciclo de reportes, ajustar umbrales.

## Salidas

- Tenant `active`

## Tablas

- `platform.tenants`

## A quién entrega

- Operador de la plataforma
- Dueño (visto bueno)

## Escalación

- Punto del checklist sin cumplir → no se pasa a active.

## Checklist final (copiado de la GUIA 4.1)

### 4.1 Checklist final

| # | Verificación | Responsable | Hecho |
|---|---|---|---|
| 1 | Acuerdo de servicio y de tratamiento de datos firmado (RNF-12) | Operador | ☐ |
| 2 | Supabase conectado mediante el skill de servidor de Supabase, con las cuatro variables en la bóveda; prueba de humo y pruebas de aislamiento OK (RNF-01). Línea base pública sin cambios; personalizaciones en la cuenta del cliente y respaldadas en su Supabase | Operador | ☐ |
| 3 | `platform.tenants` con razón social y NIT validados (o faltante aprobado por el dueño) | CEO / Operador | ☐ |
| 4 | Sucursales, unidades de negocio y usuarios con aprobadores | CEO | ☐ |
| 5 | Módulos contratados en `platform.tenant_modules` | Operador | ☐ |
| 6 | Seeds de Guatemala aplicados (tasas, ejercicio, conceptos de planilla, tipos de ausencia, reglas del CRM) | Finanzas y Contabilidad / RRHH | ☐ |
| 7 | Cada agente registrado en `platform.tenant_agents` con llave propia y módulos mínimos | Operador | ☐ |
| 8 | Todas las credenciales en la bóveda; ninguna en el chat, en logs ni en tablas | Operador | ☐ |
| 9 | Conectores en `active`, sin `needs_human` pendientes (RNF-13) | CEO | ☐ |
| 10 | Saldos de apertura validados y póliza de apertura aprobada | Finanzas y Contabilidad | ☐ |
| 11 | Historial importado con totales validados contra la fuente (sección 6 paso 8) | Agente de cada dominio | ☐ |
| 12 | Matriz agente-tablas del cliente registrada (RF-32) | CEO | ☐ |
| 13 | Problemas abiertos en `platform.data_quality_issues` revisados con el dueño | CEO | ☐ |
| 14 | Corrida en paralelo terminada y diferencias corregidas (sección 6 paso 9); duración **[por definir]** | CEO | ☐ |
| 15 | Rutinas y reportes programados según `platform.tenant_configs` | CEO | ☐ |
| 16 | Visto bueno del dueño por WhatsApp para salir en vivo | Dueño | ☐ |

## Pendientes

- PENDIENTE: Quién valida y quién aprueba (RF-40, RF-41).
- PENDIENTE: Registro del cambio de estado en auditoría (GUIA 4.2).
- PENDIENTE: Duración de la corrida en paralelo.

## Fuentes

- GUIA 4.1, 4.2
- REQ RF-40, RF-41, sección 6 pasos 9 a 11
