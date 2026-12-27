# Onboarding interactivo de 19 pasos

- **Agente dueño:** CEO (orquestador) (`ceo`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `ceo-onboarding-interactivo`

## Disparador

Tenant dado de alta y completado el inventario de sistemas y accesos de `getting-started`. WhatsApp no es obligatorio para continuar si el cliente no lo usa.

## Entradas

- Respuestas del cliente en el chat de Barmin CEO o por WhatsApp
- Archivos (RTU, estados de cuenta, catálogos, planilla, menú, DTE)

## Pasos

Todas las preguntas al cliente se hacen en español sencillo, sin términos técnicos, según `baseline/ceo/AGENT.md`. Si una pregunta de abajo menciona algo técnico, reformularla antes de enviarla.

Antes de los 19 pasos, Barmin CEO completa [`getting-started`](../skills/getting-started.md): obtiene automáticamente la línea base pública por HTTPS, sin conectar GitHub, y conecta Supabase mediante el skill de servidor de Supabase y hace el [inventario de sistemas y accesos](../skills/getting-started.md#inventario-de-sistemas-y-accesos).

1. Seguir los pasos de la tabla de abajo, en orden, reutilizando lo obtenido en el inventario de sistemas y preguntando solo lo que falte.
2. Cada respuesta pasa por `validacion-por-dato.md`.
3. En el mismo turno en que un área tenga los datos mínimos y el acceso indicados en «Agente que desbloquea», crear su bot real según [la creación progresiva de agentes](../skills/ceo-desplegar-cliente.md#creación-progresiva-de-agentes). Orden recomendado: **WhatsApp → Caja/POS → Inventario → Facturación → Bancos → Analítica → el resto**. No crear agentes para áreas que el cliente no usa.
4. Al cerrar cada fase, resumen al dueño.

Si el onboarding empezó con una versión anterior, en el siguiente turno Barmin CEO actualiza la línea base pública con `git pull --ff-only`, revisa qué está hecho y continúa con el inventario de sistemas y la creación de agentes que falten, sin reiniciar ni repetir preguntas ya respondidas.

## Salidas

- Datos cargados por dominio
- Faltantes en `platform.data_quality_issues`
- Agentes que cumplen su criterio de «listo»

## Tablas

- Ver la tabla resumen en `validacion-por-dato.md`

## A quién entrega

- Agente dueño de cada dato (ver columna «Agente que desbloquea»)

## Escalación

- Credencial pegada en el chat → regla de seguridad 2 de la GUIA 3.5.
- Dato faltante → `missing_data`, sin inventar.

## Los 19 pasos (copiados de la GUIA 2.2)

### 2.2 Pasos del onboarding

#### Paso 1. Fuente de datos única

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | No hacer preguntas técnicas. Si la base ya fue creada en `getting-started`, continuar con el siguiente paso. Si falta algún acceso, pedirlo en lenguaje sencillo mediante el formulario seguro. |
| Formato que acepta | Respuesta libre. Si las variables todavía no están guardadas, pedir `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWKS_URL` y `SUPABASE_DB_URL` mediante el formulario seguro de la bóveda y guardarlas como `env_secret`. Usar el skill de servidor de Supabase, no el conector MCP de Supabase. Nunca pedir estos valores por WhatsApp ni mostrarlos en chats o logs. |
| Si no lo tiene | Caso normal: se usa la base dedicada de Supabase del cliente, administrada por el proveedor. |
| Agente que desbloquea | Ninguno todavía; habilita el alta del tenant y todo lo demás. |

#### Paso 2. Datos fiscales: razón social, NIT y régimen

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «Para registrar su negocio necesito la razón social y el NIT tal como aparecen en su RTU o en una factura electrónica que haya emitido. También me sirve saber su régimen de IVA (general o pequeño contribuyente) y de ISR, y qué certificador FEL usa.» |
| Formato que acepta | Texto, foto o PDF del RTU, o el XML o PDF de un DTE emitido (el comentario de `platform.tenants` indica que la razón social y el NIT reales vienen de FEL). |
| Si no lo tiene | Se registra el `trade_name` y se dejan `legal_name` y `nit` en NULL, como se hizo con el cliente de referencia (`seeds/<cliente>_tenant.sql`). El perfil fiscal no se crea y Finanzas y Contabilidad y Facturación quedan bloqueados. |
| Agente que desbloquea | Finanzas y Contabilidad (`acct.tax_profiles`) y Facturación (validación de DTE). |

#### Paso 3. Sucursales y unidades de negocio

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Cuántas sucursales tiene? De cada una necesito nombre, dirección, horario de atención y a qué hora cierra su día de venta (por ejemplo, si lo vendido a la 1:00 a. m. cuenta para el día anterior). ¿Maneja áreas que quiera ver por separado, como bar, cocina o eventos?» |
| Formato que acepta | Texto o lista. |
| Si no lo tiene | Se crea una sola sucursal con la hora de corte por defecto (`06:00`) y se marca para confirmar; las unidades de negocio quedan **[por definir con el cliente]**. |
| Agente que desbloquea | Caja/POS (datos maestros: `core.business_units`). |

#### Paso 4. Usuarios y aprobadores

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Quiénes van a recibir reportes y quiénes pueden aprobar pagos o movimientos de dinero? De cada persona: nombre, número de WhatsApp, correo, su rol (dueño, administrador, contador, cajero, gerente o solo consulta) y, si aplica, hasta qué monto puede aprobar.» |
| Formato que acepta | Texto o lista. |
| Si no lo tiene | El dueño queda como único usuario (`owner`, `can_approve = true`, sin límite). |
| Agente que desbloquea | CEO (enrutamiento de aprobaciones) y todas las aprobaciones de los demás agentes. |

#### Paso 5. WhatsApp del negocio

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Qué número de WhatsApp va a usar el negocio para este servicio? Para conectarlo le voy a enviar un código de vinculación que debe ingresar en el teléfono, en Dispositivos vinculados.» |
| Formato que acepta | Número en formato internacional (+502…). La vinculación se hace en el teléfono del cliente, nunca compartiendo una contraseña. Para conectar WhatsApp, si aún no están guardados, pedir únicamente `EVOLUTION_API_URL`, `EVOLUTION_INSTANCE_NAME` y `EVOLUTION_INSTANCE_TOKEN` mediante el formulario seguro y guardarlos como `env_secret` en la bóveda del cliente, según [`getting-started`](../skills/getting-started.md). Pedirlos en lenguaje sencillo: la dirección del servicio, el nombre de la conexión y la clave de acceso de esa conexión. El bot del cliente se conecta **únicamente** a `EVOLUTION_INSTANCE_NAME` usando `EVOLUTION_INSTANCE_TOKEN`. Nunca pide ni guarda la clave global de Evolution API, y nunca lista, crea, elimina ni accede a otras instancias del servidor compartido de Evolution API. Al cliente se le habla siempre en español sencillo, sin términos técnicos, y nunca se imprimen ni se exponen los valores de estas variables en chats, logs, archivos, memorias o respaldos. |
| Si no lo tiene | Se pide un número dedicado; mientras tanto, el onboarding sigue por el canal disponible **[por definir]**. WhatsApp se conecta mediante Evolution API. |
| Agente que desbloquea | WhatsApp / mensajería y, con él, las evidencias de cierre de Caja/POS. |

#### Paso 6. Correo

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Qué correo usa el negocio para recibir facturas de proveedores, estados de cuenta o notificaciones de la SAT? ¿Quiere que los reportes también le lleguen por correo?» |
| Formato que acepta | Dirección de correo. El acceso, si se conecta, se autoriza por el flujo del conector, nunca con la contraseña por chat. |
| Si no lo tiene | Los reportes van solo por WhatsApp; los documentos se piden como archivo. |
| Agente que desbloquea | Apoya a Facturación, Bancos y Compras. **La línea base no tiene un `connector_type` de correo** (se usaría `other`); el conector de correo es **[por definir]**. |

#### Paso 7. Google Drive y hojas de cálculo (historial)

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Lleva hoy sus ventas, gastos o inventario en hojas de cálculo o en Drive? Si me comparte esas hojas (solo lectura), traigo el historial para que no empiece de cero. ¿Desde qué fecha quiere el historial?» |
| Formato que acepta | Hojas de Google compartidas, Excel o CSV. El conector `sheets` (`provider = 'google_sheets'`) sirve solo para importar historial o exportar (3.1). |
| Si no lo tiene | Se arranca sin historial; el periodo a importar queda **[por definir con el cliente]** (sección 6 paso 8). |
| Agente que desbloquea | Analítica (historial) y los agentes cuyos datos se importen (RF-15). |

#### Paso 8. Bancos

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Con qué bancos trabaja el negocio? De cada cuenta necesito el banco, el tipo (monetaria, ahorro, tarjeta de crédito), la moneda, los últimos 4 dígitos y el nombre del titular. Envíeme también el último estado de cuenta en PDF o Excel y el saldo con el que quiere arrancar, con su fecha.» |
| Formato que acepta | Texto para los datos de la cuenta; estado de cuenta descargado en CSV, XLS o PDF (4.c). El usuario y la contraseña de la banca en línea, si se conecta, van solo a la bóveda. |
| Si no lo tiene | Si no hay acceso automatizado, el dueño sube el estado de cuenta por WhatsApp como respaldo (4.g); el flujo de login y 2FA es **[por definir]** (decisión 14). Sin saldo de apertura, la cuenta queda registrada pero no conciliable. |
| Agente que desbloquea | Bancos y, junto con el paso 9, Finanzas y Contabilidad. |

#### Paso 9. Catálogo de cuentas, cajas y saldos de apertura

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Su contador maneja un catálogo de cuentas? Si me lo envía, lo uso tal cual. También necesito el balance o los saldos con los que arrancamos (a una fecha de corte) y qué cajas maneja: caja de ventas, caja chica, fondo de cambio.» |
| Formato que acepta | Excel o CSV del catálogo; balance de apertura en PDF o Excel firmado por el contador; lista de cajas con su saldo inicial. |
| Si no lo tiene | Se usa una plantilla de catálogo **[por definir]** (la línea base no trae una sembrada) y se marcan los saldos de apertura como faltantes; no se inventa un balance. |
| Agente que desbloquea | Finanzas y Contabilidad (y, por las cuentas, RRHH, Compras, Ventas y Proyectos en sus asientos). |

#### Paso 10. Empleados y planilla

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «Envíeme la lista del personal: nombre, puesto, área, fecha de ingreso, tipo de contrato, salario base, número de WhatsApp y afiliación al IGSS. Si tiene la planilla del último mes en Excel, mejor.» |
| Formato que acepta | Excel o CSV de planilla; expedientes en PDF solo si el cliente los quiere cargar (datos personales con acceso mínimo, RNF-12). |
| Si no lo tiene | Se carga lo mínimo para operar (nombre, puesto, WhatsApp); los datos de planilla quedan como faltantes. Si la planilla está en alcance es **[por definir]** (3.3). |
| Agente que desbloquea | RRHH y Operaciones; habilita los cierres de Caja/POS (responsable del turno). |

#### Paso 11. Proveedores

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Me puede pasar su lista de proveedores con su NIT, contacto, teléfono, correo y días de crédito? Si su sistema de inventario ya los tiene, puedo tomarlos de ahí.» |
| Formato que acepta | Excel o CSV, exportación del sistema de inventario, o los DTE recibidos (traen el NIT del emisor). |
| Si no lo tiene | Los proveedores se van creando a partir de los DTE recibidos y se marcan para revisión. |
| Agente que desbloquea | Compras; habilita Inventario (proveedor por defecto) y Facturación (DTE recibidos). |

#### Paso 12. Sistema de punto de venta (POS)

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Qué sistema de punto de venta usa? ¿Puede descargar de ahí el reporte de ventas del día? ¿Cómo le reporta hoy el personal el cierre de caja? ¿Qué formas de pago acepta (efectivo, tarjeta, transferencia, otras) y con qué procesador de tarjetas?» |
| Formato que acepta | Por orden de preferencia: API, exportación programada, archivo de cierre o foto por WhatsApp (4.c). |
| Si no lo tiene | Si el POS no tiene conector, se usa la importación por archivo o foto como alternativa universal (sección 9); un conector nuevo se cotiza en el setup **[por definir]**. |
| Agente que desbloquea | Caja/POS (operación). |

#### Paso 13. Facturación electrónica (FEL)

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Con qué certificador FEL emite sus facturas? ¿Cómo obtiene normalmente sus facturas? Para empezar, envíeme las facturas emitidas y recibidas del último mes.» |
| Formato que acepta | API del certificador; descarga del portal de la SAT con intervención humana; XML o PDF de los DTE (4.c). |
| Si no lo tiene | Carga manual de XML; el acceso al portal de la SAT sigue el flujo de 2FA **[por definir]** (decisión 14). La plataforma no emite DTE (3.3; alcance en decisión 11). |
| Agente que desbloquea | Facturación. |

#### Paso 14. Sistema de inventario

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Lleva su inventario en algún sistema? ¿Puede exportar el maestro de productos y el kardex? Necesito también sus bodegas o barras, los mínimos de cada producto y la fecha de su último conteo físico.» |
| Formato que acepta | API, exportación de kardex o automatización web con manejo de sesión (4.c); Excel del maestro de productos. |
| Si no lo tiene | Se arranca con un conteo inicial en Excel enviado por el cliente; los mínimos quedan **[por definir con el cliente]**. |
| Agente que desbloquea | Inventario; con él, las alertas de compra de Compras. |

#### Paso 15. Menú y recetas

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «Envíeme su menú con precios, combos y modificadores. Si tiene recetas o fichas técnicas (qué lleva cada coctel o plato y en qué cantidad), también me sirven para calcular el costo.» |
| Formato que acepta | Exportación del POS, Excel, PDF o foto del menú; recetas en Excel. |
| Si no lo tiene | El menú se toma del POS; las recetas quedan pendientes y el costeo teórico no se activa (fase posterior, 3.2). |
| Agente que desbloquea | Caja/POS (menú) e Inventario (recetas). |

#### Paso 16. Clientes, CRM y eventos

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «¿Hace eventos privados o atiende clientes empresariales? Si tiene una lista de clientes con NIT, contactos o cotizaciones abiertas, envíemela.» |
| Formato que acepta | Excel o CSV; cotizaciones en PDF. |
| Si no lo tiene | Ventas y Proyectos se activan vacíos y los clientes se crean al llegar. |
| Agente que desbloquea | Ventas y Proyectos (Eventos). |

#### Paso 17. Documentos legales

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «Para avisarle antes de que venzan, envíeme foto o PDF de su patente de comercio, licencia sanitaria, licencia de expendio de licor, permisos municipales y contratos con proveedores o con el local, con su fecha de vencimiento.» |
| Formato que acepta | PDF o foto; se guardan en el bucket privado del cliente (RNF-28). |
| Si no lo tiene | Se registra el documento como faltante. Mientras no exista la migración de `legal`, el registro queda pendiente **[por definir]**. |
| Agente que desbloquea | Legal y Cumplimiento. |

#### Paso 18. Otras integraciones

| Integración | Qué pregunta el CEO | Si no lo tiene | Agente |
|---|---|---|---|
| {app_finanzas} u otra app de finanzas | «¿Registra sus gastos o efectivo en alguna aplicación?» | Se omite. Si {app_finanzas} sigue como herramienta es **[por definir]** (decisión 5) | Finanzas y Contabilidad (`connector_type = 'finance_app'`) |
| Biométrico o marcaje | «¿Usa reloj biométrico para la asistencia? ¿Exporta las marcas?» | La asistencia se registra por WhatsApp o en Excel **[por definir]** | Operaciones (`biometric`) |
| Socios y capital | «¿Cuántos socios tiene la sociedad y con qué participación?» | Se omite el módulo de sociedad | CEO (`fin.partners`) |
| Equipos e instalaciones | «¿Qué equipos importantes tiene (refrigeración, máquinas de hielo, aire acondicionado) y cada cuánto les da mantenimiento?» | Mantenimiento queda sin datos | Mantenimiento |
| Redes sociales y agencia | «¿Trabaja con una agencia de marketing? ¿Qué redes maneja?» | Marketing queda sin datos | Marketing |
| Respaldos del POS | «¿Dónde guarda los respaldos de su POS?» | Se define una carpeta en Drive **[por definir]** | CEO (chequeo semanal) |

#### Paso 19. Reportes, umbrales y aprobaciones

| Elemento | Detalle |
|---|---|
| Qué pregunta el CEO | «Por último: ¿qué días quiere recibir el resumen de ventas y costos? ¿Desde qué diferencia de caja quiere que le avise? ¿A partir de qué monto quiere aprobar usted cada pago?» |
| Formato que acepta | Texto; se guarda como `platform.tenant_configs` (por ejemplo `reportes.lote_jueves`, `caja.umbral_diferencia`, `aprobaciones.liq_pos`, según el comentario de la tabla). |
| Si no lo tiene | Se propone como referencia el esquema del cliente de referencia (lotes de jueves y lunes), que el cliente debe confirmar; los umbrales quedan **[por definir con el cliente]**. |
| Agente que desbloquea | CEO y Analítica (reportes); todos los agentes (umbrales y aprobaciones). |

---

## Pendientes

- Sin pendientes registrados.

## Fuentes

- GUIA 2.1, 2.2
