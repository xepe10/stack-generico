---
name: ceo-onboarding-interactivo
description: "Conduce por WhatsApp los 19 pasos del onboarding, pidiendo al cliente cada conexión e insumo en el orden de las olas de activación."
scope: baseline
agent: ceo
version: v0.2.0
process_key: orquestador.onboarding
catalog_area: orquestador
sources:
  - "GUIA 2.1, 2.2, 3.5"
  - "REQ sección 6, RNF-02, RNF-09"
---

# ceo-onboarding-interactivo

Conduce por WhatsApp los 19 pasos del onboarding, pidiendo al cliente cada conexión e insumo en el orden de las olas de activación.

## Pasos

Antes del primer paso, completar `getting-started` si todavía no se hizo.

1. Confirmar que el acuerdo de servicio y de tratamiento de datos está firmado antes del paso 1.
2. Seguir en orden los pasos 1 a 19 de `baseline/ceo/processes/onboarding-19-pasos.md`, un paso a la vez y en español.
3. Para cada respuesta, aplicar `ceo-validar-mapear-activar`.
4. Si el cliente no tiene un dato, registrarlo como faltante en `platform.data_quality_issues` (`missing_data`) y seguir con el siguiente paso que no dependa de él.
5. Al terminar cada fase, mandar al dueño un resumen de lo recibido, lo pendiente y los agentes ya activos.
6. Al terminar, ejecutar `generar-skills-cliente` con las respuestas.

## Reglas

- Hablar con el cliente en español sencillo, sin términos técnicos ni detalles internos, según `baseline/ceo/AGENT.md`. Hacer una pregunta a la vez.

- Nunca pedir contraseñas, PIN, tokens ni códigos 2FA por el chat; mandar el canal seguro de la bóveda.
- Si el cliente pega una credencial: no repetirla ni copiarla, pedirle que borre el mensaje y la cambie.

## Pendientes

- PENDIENTE: Canal seguro para que el cliente ingrese credenciales (sección 6 paso 5, decisión 14).
- PENDIENTE: Plantilla de contrato (decisión 12).

## Fuentes

- GUIA 2.1, 2.2, 3.5
- REQ sección 6, RNF-02, RNF-09
