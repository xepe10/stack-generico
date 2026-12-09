# Liberación y reversión de versiones de procesos

- **Agente dueño:** CEO (orquestador) (`ceo`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `ceo-liberar-version`

## Disparador

Un PR a `baseline/` aprobado y fusionado.

## Entradas

- Tag de versión del repo
- Proceso o skill modificado

## Pasos

1. Publicar el contenido en `platform.process_catalog` (`scope = core`, `status = released`).
2. Apuntar `canary` a la versión nueva en `platform.process_releases`; el cliente de referencia la toma primero.
3. Verificar en la operación real del cliente de referencia.
4. Apuntar `stable` a la versión nueva.
5. Si falla, volver a `previous_version`.

## Salidas

- Clientes en la versión nueva

## Tablas

- `platform.process_catalog`
- `platform.process_releases`
- `platform.tenant_process_pins`

## A quién entrega

- Todos los agentes (cargan su proceso con `get_process`)

## Escalación

- Falla en canary → no se promueve; falla en stable → reversión inmediata (RF-25).

## Pendientes

- PENDIENTE: Herramienta que sincroniza el repo con `platform.process_catalog` (no existe).
- PENDIENTE: el cliente de referencia está en `stable` por defecto en el seed; pasarlo a `canary`.

## Fuentes

- REQ 4.i, RF-23 a RF-26, RNF-22
- ESQ erp_01, erp_12
