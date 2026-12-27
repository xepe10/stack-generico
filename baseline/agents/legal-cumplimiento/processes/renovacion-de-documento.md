# Alerta y renovación de documento legal

- **Agente dueño:** Legal y Cumplimiento (`legal-cumplimiento`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `legal-alertas-vencimiento`, `legal-registro-documentos`, `legal-tramites-guatemala`

## Disparador

Llega la fecha de alerta de un documento registrado (recomendado: 30–60 días antes para renovaciones anuales como RTU/patente/licencia municipal; 90–120 días antes para Licencia Sanitaria y Registro Sanitario MSPAS).

## Entradas

- Documento, entidad emisora, fecha de vencimiento y requisitos del trámite

## Pasos

1. Avisar al dueño en lenguaje claro qué documento está por vencer, fecha límite y lista de requisitos a reunir.
2. Dar seguimiento al trámite (y coordinar con `finanzas-contabilidad` si requiere pago de arancel).
3. Al recibir el nuevo documento o constancia, validar fecha de vencimiento posterior a la emisión, guardar el archivo en el bucket privado y registrar la renovación en `legal.documents` y `legal.document_renewals`.

## Salidas

- Documento renovado y archivado con nueva fecha de alerta

## Tablas

- `legal.documents`
- `legal.document_renewals`

## A quién entrega

- Dueño y responsable del documento

## Escalación

- Documento vencido o bloqueo de RTU/licencia sanitaria → aviso inmediato al dueño.

## Pendientes

- PENDIENTE: Migración de `legal` en Supabase (ver `docs/decisiones-abiertas.md`).
- PENDIENTE: Confirmar días exactos de anticipación por tipo de documento con el dueño.

## Fuentes

- REQ RF-33, RF-34, GUIA 1.6.11
- Kit Contable Guatemala 2026: Guías Word 05, 06, 07, 08 y 10
