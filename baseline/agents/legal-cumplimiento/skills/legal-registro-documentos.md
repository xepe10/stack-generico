---
name: legal-registro-documentos
description: "Registra documentos legales, patentes, RTU, licencias sanitarias, permisos municipales y contratos con su vencimiento y archivo en el bucket privado."
scope: baseline
agent: legal-cumplimiento
version: v0.3.0
process_key: extension.legal_documentos
catalog_area: extension
params: [almacen_archivos]
sources:
  - "REQ 4.k, RF-33, RNF-28"
  - "GUIA 2.2 paso 17, 3.2"
  - "Kit Contable Guatemala 2026 (Guías Word 01-10)"
---

# legal-registro-documentos

Registra documentos legales, patentes, RTU, licencias sanitarias, permisos municipales y contratos con su vencimiento y archivo en el bucket privado.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{almacen_archivos}`

## Pasos

1. Recibir foto o PDF del documento (paso 17 del onboarding o renovación).
2. Validar tipo dentro del catálogo de cumplimiento Guatemala:
   - Patente de comercio (empresa y sociedad) y nombramiento de representante legal
   - Constancia de RTU actualizado (personas jurídicas: anual en mes de constitución)
   - Licencia sanitaria del establecimiento (MSPAS / DRCA — vigencia 5 años)
   - Registro sanitario de productos alimenticios empacados (MSPAS / DRCA — vigencia 5 años)
   - Licencia / patente municipal de funcionamiento, visto bueno de Bomberos, licencia ambiental MARN, licencia de expendio de licor
   - Inscripción patronal IGSS (número patronal) y autorización de Libro de Salarios MINTRAB
   - Contratos con el local, proveedores y tarjetas de circulación de vehículos
3. Verificar que la fecha de vencimiento sea posterior a la emisión, guardar el archivo en el bucket privado del cliente y registrar en `legal.documents`.

## Pendientes

- PENDIENTE: Migración de `legal`.
- PENDIENTE: Valores de `status`.

## Fuentes

- REQ 4.k, RF-33, RNF-28, GUIA 2.2 paso 17, 3.2
- Kit Contable Guatemala 2026 (Guías Word 01–10)
