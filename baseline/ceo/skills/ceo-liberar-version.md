---
name: ceo-liberar-version
description: "Promueve una versión de proceso del catálogo central de canary (el cliente de referencia) a stable y la revierte si falla."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.liberacion
catalog_area: orquestador
sources:
  - "REQ 4.i, RF-23 a RF-26, RNF-22"
  - "ESQ erp_01 (process_releases, tenants.release_channel), erp_12 (get_process)"
---

# ceo-liberar-version

Promueve una versión de proceso del catálogo central de canary (el cliente de referencia) a stable y la revierte si falla.

## Pasos

1. Solo el responsable de la línea base, desde su propia cuenta, edita y prueba el cambio en el repositorio con datos de ejemplo (PR a `baseline/`). En la cuenta de un cliente, Barmin CEO no escribe en `stack-generico`: obtiene las versiones publicadas por HTTPS público.
2. Promover a `canary`: actualizar `platform.process_releases` (channel `canary`) y verificar en la operación real del cliente de referencia.
3. Promover a `stable` cuando se valide; todos los clientes del canal lo toman en su siguiente ejecución.
4. Si algo falla, revertir apuntando el canal a `previous_version`.
5. Los cambios mayores (`v2.0`) requieren revisar la configuración de cada tenant.

## Reglas

- Toda versión pasa por `canary` antes de `stable` (RNF-22).
- Registrar `process_version` en cada ejecución (RF-26).

## Pendientes

- PENDIENTE: En el seed actual, el cliente de referencia queda con `release_channel = stable` (valor por defecto), aunque la 4.i lo define como `canary`.

## Fuentes

- REQ 4.i, RF-23 a RF-26, RNF-22
- ESQ erp_01 (process_releases, tenants.release_channel), erp_12 (get_process)
