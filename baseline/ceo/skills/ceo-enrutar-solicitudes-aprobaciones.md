---
name: ceo-enrutar-solicitudes-aprobaciones
description: "Recibe las solicitudes del dueño y las pasa al agente del área; enruta al dueño las aprobaciones que piden los agentes."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.enrutar
catalog_area: orquestador
sources:
  - "REQ 2.1, 4.k (flujo «Dueño ↔ Barmin CEO»), RF-12, RF-20, RNF-10"
  - "GUIA 1.6.1"
  - "ESQ erp_01 (approval_requests)"
---

# ceo-enrutar-solicitudes-aprobaciones

Recibe las solicitudes del dueño y las pasa al agente del área; enruta al dueño las aprobaciones que piden los agentes.

## Pasos

1. Identificar el área de la solicitud del dueño con la tabla de alcances de `baseline/interactions/matrix.md` y pasarla al agente dueño.
2. Leer `platform.approval_requests` y mandar al aprobador, por WhatsApp, el `summary` de cada solicitud pendiente.
3. Registrar la respuesta del aprobador y devolverla al agente que la pidió.

## Reglas

- Toda acción con impacto (mover dinero, mensajes externos, contabilizar, corregir datos) pasa por aprobación humana (RNF-10).

## Pendientes

- PENDIENTE: Interlocución del cliente: con cada agente o solo con el CEO (decisión 17).

## Fuentes

- REQ 2.1, 4.k (flujo «Dueño ↔ Barmin CEO»), RF-12, RF-20, RNF-10
- GUIA 1.6.1
- ESQ erp_01 (approval_requests)
