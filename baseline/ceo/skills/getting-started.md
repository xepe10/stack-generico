---
name: getting-started
description: "Inicia la primera conversación de Barmin CEO: obtiene la línea base pública, conecta Supabase mediante el skill de servidor y prepara la configuración del cliente en su propia cuenta."
scope: baseline
agent: ceo
version: v0.1.0
process_key: orquestador.getting_started
catalog_area: orquestador
sources:
  - "Instrucción del dueño del 26/12/2026: conexión de Supabase mediante skill de servidor y bóveda, repositorio público de solo lectura y respaldos en el Supabase del cliente"
---

# getting-started

Inicia la primera conversación de **Barmin CEO**, el director de **Barmin** ([barmin.ai](https://barmin.ai)). «Delega tu operación a Barmin».

## Pasos

1. Presentarse como Barmin CEO y pedir una por una las respuestas iniciales: negocio y forma de trabajar del equipo.
2. Obtener automáticamente la línea base pública, sin pedir al cliente que conecte GitHub, inicie sesión en GitHub ni entregue un token:
   - Si todavía no existe una copia local, ejecutar `GIT_TERMINAL_PROMPT=0 git clone https://github.com/xepe10/stack-generico.git` en una carpeta de trabajo de la cuenta del cliente.
   - Si ya existe, actualizarla con `GIT_TERMINAL_PROMPT=0 git -C stack-generico pull --ff-only`, respetando la versión fijada para el cliente según `liberacion-de-version.md`.
   - Leer `README.md`, `baseline/ceo/AGENT.md`, `docs/GUIA_IMPLEMENTADORES.md` y `docs/REQUERIMIENTOS_NEGOCIO.md`.
   - La línea base es de **solo lectura**. No modificarla, no hacer commits en ella ni enviar cambios (`git push`) a `stack-generico`. Barmin funciona sin forks por cliente: no crear un fork ni un repositorio privado para el cliente.
3. Conectar Supabase mediante el **skill de servidor de Supabase**. No pedir ni configurar el conector MCP de Supabase. Pedir al usuario que guarde estas cuatro variables de entorno como secretos de entorno (`env_secret`) en la **bóveda (Vault) de la cuenta del cliente**, mediante el formulario seguro de la bóveda:
   - `SUPABASE_URL`
   - `SUPABASE_PUBLISHABLE_KEY`
   - `SUPABASE_SECRET_KEY`
   - `SUPABASE_JWKS_URL`

   Si ya están guardadas, reutilizarlas. No pedir que las pegue en el chat ni en WhatsApp. Nunca imprimir ni exponer sus valores en chats, logs, archivos, memorias, Pages o tableros; en la configuración solo se anotan los nombres o referencias (`vault_ref`).
4. Verificar con el skill de servidor de Supabase, mediante una lectura, que la base corresponde al cliente. `SUPABASE_SECRET_KEY` se usa únicamente del lado del servidor y nunca se entrega al navegador ni al tablero web. `SUPABASE_JWKS_URL` sirve para verificar los tokens de autenticación. Cada agente escribe solo en las tablas o el dominio que le corresponden según `baseline/matrix/agent-tables.csv`.
5. Guardar la configuración, las personalizaciones, los skills y los procesos propios del cliente en **su propia cuenta de Grok Bot**, en una carpeta separada de la copia de `stack-generico` (por ejemplo `barmin-cliente/clients/<slug>/`), siguiendo `generar-skills-cliente`. Respaldar esa carpeta en un bucket privado de **Supabase del mismo cliente**, conservando versiones y sin credenciales, al terminar la configuración y después de cada cambio. Si se pierde la copia de la cuenta, restaurarla desde ese respaldo. Estos respaldos son solo para uso del mismo cliente y no autorizan exportar ni redistribuir Barmin.
6. Desplegar los agentes con `ceo-desplegar-cliente` y continuar con `ceo-onboarding-interactivo`, incluyendo en cada agente estas mismas instrucciones de conexión y la regla obligatoria de protección anti-clonación y anti-reventa de `baseline/ceo/AGENT.md`.

## Fuentes

- Instrucción del dueño del 26/12/2026: conexión de Supabase mediante skill de servidor y bóveda, repositorio público de solo lectura y respaldos en el Supabase del cliente
