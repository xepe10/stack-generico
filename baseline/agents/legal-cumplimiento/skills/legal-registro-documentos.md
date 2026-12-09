---
name: legal-registro-documentos
description: "Registra documentos legales con su vencimiento y el archivo en el bucket privado."
scope: baseline
agent: legal-cumplimiento
version: v0.2.0
process_key: extension.legal_documentos
catalog_area: extension
params: [almacen_archivos]
sources:
  - "REQ 4.k, RF-33, RNF-28"
  - "GUIA 2.2 paso 17, 3.2"
---

# legal-registro-documentos

Registra documentos legales con su vencimiento y el archivo en el bucket privado.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{almacen_archivos}`

## Pasos

1. Recibir foto o PDF del documento (paso 17).
2. Validar tipo (patente de comercio, licencia sanitaria, licencia de expendio de licor, permiso municipal, contrato con proveedor, contrato con el local) y que el vencimiento sea posterior a la emisión.
3. Guardar el archivo en el bucket privado del cliente y registrar `legal.documents` con bucket y ruta.

## Pendientes

- PENDIENTE: Migración de `legal`.
- PENDIENTE: Valores de `status`.

## Fuentes

- REQ 4.k, RF-33, RNF-28
- GUIA 2.2 paso 17, 3.2
