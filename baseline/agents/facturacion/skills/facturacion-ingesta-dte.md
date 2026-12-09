---
name: facturacion-ingesta-dte
description: "Ingesta diaria de DTE emitidos y recibidos desde el {certificador_fel}, sin duplicados y vinculados."
scope: baseline
agent: facturacion
version: v0.2.0
process_key: facturacion.ingesta_dte
catalog_area: facturacion
params: [certificador_fel]
sources:
  - "REQ 2.1, 3.3, RF-08"
  - "GUIA 3.2"
  - "PERFIL-Facturacion"
  - "CONV-Facturacion"
---

# facturacion-ingesta-dte

Ingesta diaria de DTE emitidos y recibidos desde el {certificador_fel}, sin duplicados y vinculados.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{certificador_fel}`

## Pasos

1. Descargar los XML de emitidos y recibidos del periodo desde el {certificador_fel} (API o portal con intervención humana).
2. Registrar una fila por autorización en `fel.documents` (con líneas en `fel.document_lines` y retenciones en `fel.withholdings`); no duplicar por número de autorización.
3. Marcar las anuladas (`status = anulado`).
4. En recibidos, vincular el NIT del emisor con un proveedor; avisar a Compras y Finanzas del DTE recibido.
5. En emitidos, comparar contra ventas del POS; las diferencias van a `fel_pos_mismatch`.

## Reglas

- No emite, anula ni modifica DTE.
- Nunca muestra contraseñas en el chat.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ 2.1, 3.3, RF-08
- GUIA 3.2
- PERFIL-Facturacion
- CONV-Facturacion
