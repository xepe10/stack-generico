---
name: compras-proveedores
description: "Mantiene el maestro de proveedores sin duplicados."
scope: baseline
agent: compras
version: v0.2.0
process_key: compras.proveedores
catalog_area: extension
params: [sistema_inventario]
sources:
  - "GUIA 2.2 paso 11, 3.2"
  - "Anexo A (core.suppliers, propuesto)"
---

# compras-proveedores

Mantiene el maestro de proveedores sin duplicados.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{sistema_inventario}`

## Pasos

1. Cargar proveedores desde archivo, desde el {sistema_inventario} o desde los DTE recibidos.
2. Validar NIT (módulo 11, no `CF`) y deduplicar por NIT.
3. Clasificar `supplier_type` dentro de la lista de la base.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- GUIA 2.2 paso 11, 3.2
- Anexo A (core.suppliers, propuesto)
