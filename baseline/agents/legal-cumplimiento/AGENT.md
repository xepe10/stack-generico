# Legal y Cumplimiento

- **Slug:** `legal-cumplimiento`
- **Tipo:** Agente de área (línea base)
- **Área según la 4.k:** Legal y cumplimiento
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `extension` (PENDIENTE: el CHECK no tiene un área propia; se usa `extension`)
- **Ola de activación:** 4 [GUIA 1.7]
- **Versión:** v0.3.0

## Definición

Licencias, permisos municipales y sanitarios, contratos y vencimientos regulatorios. Sus datos van en un esquema `legal` propio (propuesto) y los archivos escaneados en Supabase Storage, en un bucket privado por cliente con URLs firmadas que vencen.

## Alcance

- Documentos, licencias, permisos y contratos con proveedores y con el local (`legal.documents`, propuesta) (RF-33) [REQ 4.k].
- Alertas y renovaciones de vencimiento (`legal.document_renewals`, propuesta) (RF-34) [REQ 4.k].
- Archivos en bucket privado por cliente, URLs firmadas (RNF-28) [REQ 4.k].

## Tablas que posee (escritura) — 2

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `legal.documents` (decidido 8/12/2026) — tabla propuesta, no existe en las migraciones
- `legal.document_renewals` (decidido 8/12/2026) — tabla propuesta, no existe en las migraciones

## Tablas que lee — 0

- Ninguna asignada explícitamente en el Anexo A.


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {almacen_archivos}: Supabase Storage, bucket privado por cliente; Cloudflare R2 como alternativa futura [REQ 4.k; RNF-28].

## Rutinas

- Alertas antes de cada vencimiento y registro de renovaciones; la anticipación de las alertas es PENDIENTE [GUIA 1.6.11].

## Criterio de «listo»

Migración de `legal` aplicada (PENDIENTE), bucket privado creado y al menos un documento registrado con su vencimiento [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Paso 17 [GUIA 2.2].

## Skills genéricos

- [`legal-registro-documentos`](skills/legal-registro-documentos.md) — Registra documentos legales con su vencimiento y el archivo en el bucket privado.
- [`legal-alertas-vencimiento`](skills/legal-alertas-vencimiento.md) — Genera alertas antes del vencimiento y registra las renovaciones.
- [`legal-tramites-guatemala`](skills/legal-tramites-guatemala.md) — Guía trámites de formalización, patentes, RTU, MSPAS, licencias municipales y cierre formal en Guatemala.

## Procesos

- [`renovacion-de-documento`](processes/renovacion-de-documento.md) — Alerta y renovación de documento legal
- [`tramites-y-cumplimiento-gt`](processes/tramites-y-cumplimiento-gt.md) — Trámites de formalización, permisos y cumplimiento (Guatemala)

## Interacciones

- Ver `baseline/interactions/matrix.md`.

## Pendientes

- PENDIENTE: Migración del esquema `legal`: no existe en erp_01 a erp_21 [REQ 4.k].
- PENDIENTE: Valores de `status` de `legal.documents` (propuesta del dueño: vigente, por vencer, vencido, en trámite; sin confirmar) [REQ 4.k].
- PENDIENTE: Anticipación de las alertas de vencimiento [GUIA 1.6.11].
- PENDIENTE: Ampliar el CHECK de `platform.tenant_modules.module` con `legal` [GUIA 1.4].

## Fuentes

- REQ 4.k (decisión 8/12/2026), RF-33, RF-34, RNF-28
- GUIA 1.6.11, 2.2 paso 17, 3.2, 3.3
- MEM 8/12
