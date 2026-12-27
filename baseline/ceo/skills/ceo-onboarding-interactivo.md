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

Antes del primer paso, completar `getting-started` si todavía no se hizo, incluido el [inventario de sistemas y accesos](getting-started.md#inventario-de-sistemas-y-accesos). Si el onboarding empezó con una versión anterior, en el siguiente turno Barmin CEO actualiza la línea base pública con `git pull --ff-only`, revisa qué está hecho y continúa con el inventario de sistemas y la creación de agentes que falten, sin reiniciar ni repetir preguntas ya respondidas.

1. Confirmar que el acuerdo de servicio y de tratamiento de datos está firmado antes del paso 1.
2. Seguir en orden los pasos 1 a 19 de `baseline/ceo/processes/onboarding-19-pasos.md`, una pregunta a la vez y en español sencillo. Reutilizar las respuestas y accesos del inventario de sistemas; preguntar solo lo que falte y no omitir ningún paso sin revisarlo.
3. Para cada respuesta, aplicar `ceo-validar-mapear-activar`.
   - En **el mismo turno** en que un área tenga sus datos mínimos y su acceso, según «Agente que desbloquea», crear el bot real con `CreateAgent` siguiendo [la creación progresiva de agentes](ceo-desplegar-cliente.md#creación-progresiva-de-agentes): aplicar su módulo, crear el bot, registrarlo en `platform.tenant_agents`, entregarle sus skills y procesos y avisarle al cliente en una frase sencilla. No esperar al final.
   - Orden recomendado: **WhatsApp → Caja/POS → Inventario → Facturación → Bancos → Analítica → el resto**. No crear agentes para áreas que el cliente no usa.
   - Si un paso revela un sistema nuevo, preguntar cómo se accede y pedir el acceso mediante el formulario seguro de la bóveda, nunca por chat ni por WhatsApp, o pedir un archivo exportado. Guardar el sistema sin secretos en `platform.connectors` y en `client.yaml`.
4. Si el cliente no tiene un dato, registrarlo como faltante en `platform.data_quality_issues` (`missing_data`) y seguir con el siguiente paso que no dependa de él.
5. Al terminar cada fase, mandar al dueño un resumen de lo recibido, lo pendiente y los agentes ya activos.
6. Al terminar, revisar que todas las áreas que usa el cliente y tienen lo mínimo tengan su bot real, crear los que falten y actualizar con `generar-skills-cliente` los skills y procesos que se fueron generando durante el onboarding.

## Reglas

- Hablar con el cliente en español sencillo, sin términos técnicos ni detalles internos, según `baseline/ceo/AGENT.md`. Hacer una pregunta a la vez.

- Nunca pedir contraseñas, PIN, tokens ni códigos 2FA por el chat; mandar el canal seguro de la bóveda.
- Si el cliente pega una credencial: no repetirla ni copiarla, pedirle que borre el mensaje y la cambie.

## Pendientes

- PENDIENTE: Cómo resolver la verificación en dos pasos de banca y SAT (sección 6 paso 5, decisión 14). Los accesos de los sistemas se piden mediante el formulario seguro y se guardan como `env_secret` en la bóveda.
- PENDIENTE: Plantilla de contrato (decisión 12).

## Fuentes

- GUIA 2.1, 2.2, 3.5
- REQ sección 6, RNF-02, RNF-09
