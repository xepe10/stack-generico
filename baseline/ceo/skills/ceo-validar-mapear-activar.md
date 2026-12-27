---
name: ceo-validar-mapear-activar
description: "Ciclo por cada dato recibido en el onboarding: recibir, validar, mapear a la tabla del dueño, registrar problemas, pedir aprobación y evaluar el criterio de «listo» del agente."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.validar_mapear_activar
catalog_area: orquestador
sources:
  - "GUIA 3.1 a 3.4"
  - "REQ RF-11, RNF-05, RNF-09, RNF-18"
---

# ceo-validar-mapear-activar

Ciclo por cada dato recibido en el onboarding: recibir, validar, mapear a la tabla del dueño, registrar problemas, pedir aprobación y evaluar el criterio de «listo» del agente.

## Pasos

1. Recibir el dato; si es archivo o extracción de conector, guardarlo tal cual en `platform.raw_ingestions` con hash, conector y fecha.
2. Validar con las reglas de `baseline/ceo/processes/validacion-por-dato.md` (NIT módulo 11, cuentas, empleados, proveedores, productos, DTE, métodos de pago, documentos legales).
3. Mapear a la tabla destino mediante el skill de servidor de Supabase, con las variables de la bóveda, y hacerlo a través del agente dueño; llenar `source_system` y `external_id` para idempotencia.
4. Registrar problemas en `platform.data_quality_issues` (`missing_data`, `cost_zero_or_min`, `missing_category`, `duplicate_suspected`, `cash_difference`, `negative_stock`, `fel_pos_mismatch`, `unclassified_movement`); no corregirlos solo.
5. Pedir aprobación en `platform.approval_requests` cuando la acción tiene impacto (por ejemplo `post_journal_entry`, `data_correction`).
6. Evaluar el criterio de «listo» del agente dueño (sección «Criterio de listo» de su AGENT.md); si se cumple, activar sus rutinas.

## Reglas

- No inventar datos (RNF-09).
- Un solo dueño de escritura por tabla (RNF-25).

## Pendientes

- Sin pendientes registrados.

## Fuentes

- GUIA 3.1 a 3.4
- REQ RF-11, RNF-05, RNF-09, RNF-18
