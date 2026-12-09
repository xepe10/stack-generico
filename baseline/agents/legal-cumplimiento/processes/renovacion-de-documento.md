# Alerta y renovación de documento legal

- **Agente dueño:** Legal y Cumplimiento (`legal-cumplimiento`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `legal-alertas-vencimiento`, `legal-registro-documentos`

## Disparador

Llega la fecha de alerta de un documento.

## Entradas

- Documento y vencimiento

## Pasos

1. Avisar.
2. Seguir el trámite.
3. Registrar la renovación y el nuevo archivo.

## Salidas

- Documento renovado

## Tablas

- `legal.documents`
- `legal.document_renewals`

## A quién entrega

- Dueño y responsable del documento

## Escalación

- Documento vencido → aviso al dueño.

## Pendientes

- PENDIENTE: Migración de `legal`.
- PENDIENTE: Anticipación.

## Fuentes

- REQ RF-33, RF-34
- GUIA 1.6.11
