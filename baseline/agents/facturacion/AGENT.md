# Facturación (soporte de Finanzas y Contabilidad)

- **Slug:** `facturacion`
- **Tipo:** Agente de soporte (línea base)
- **Área según la 4.k:** Finanzas y contabilidad (sub-rol: DTE/FEL)
- **`agent_kind` en `platform.tenant_agents`:** `module`
- **Área en `platform.process_catalog`:** `facturacion`
- **Ola de activación:** 3 [GUIA 1.7]
- **Versión:** v0.3.0

## Definición

DTE/FEL emitidos y recibidos, sus líneas y retenciones. Solo lee o registra: no emite ni anula. Es un sub-rol del área de Finanzas y contabilidad según la 4.k.

## Alcance

- Ingesta de DTE emitidos y recibidos y vínculo con ventas, compras o gastos (RF-08) [REQ 5.1].
- Sin duplicados por número de autorización; diferencias contra el POS → `fel_pos_mismatch` [GUIA 3.2].
- No emite, anula ni modifica DTE [PERFIL-Facturacion; REQ 3.3].

## Tablas que posee (escritura) — 3

Del Anexo A de la REQ v1.9 (`baseline/matrix/agent-tables.csv`). Una sola dueña de escritura por tabla.

- `fel.documents`
- `fel.document_lines`
- `fel.withholdings`

## Tablas que lee — 0

- Ninguna asignada explícitamente en el Anexo A.


Además, las tablas marcadas «Todos los agentes» en el Anexo A (clientes, métodos de pago, unidades de negocio, tipo de cambio, configuración del tenant).

## Conexiones

Los nombres entre llaves son parámetros que se llenan en `clients/<cliente>/client.yaml`.

- {certificador_fel}: API del certificador, luego descarga del portal con intervención humana (4.c) [GUIA 1.6.14].

## Rutinas

- Ingesta diaria de DTE [REQ 2.1; GUIA 1.6.14].

## Criterio de «listo»

NIT del negocio validado y DTE de prueba ingeridos y vinculados [GUIA 3.3].

## Paso del onboarding que lo desbloquea

Pasos 2 y 13 [GUIA 2.2].

## Skills genéricos

- [`facturacion-ingesta-dte`](skills/facturacion-ingesta-dte.md) — Ingesta diaria de DTE emitidos y recibidos desde el {certificador_fel}, sin duplicados y vinculados.
- [`facturacion-conciliacion-fel-y-let`](skills/facturacion-conciliacion-fel-y-let.md) — Concilia DTE del Visor IVA SAT contra Libros de Compras/Ventas y prepara carga LET / IECV.

## Procesos

- [`ingesta-diaria-dte`](processes/ingesta-diaria-dte.md) — Ingesta diaria de DTE
- [`conciliacion-fel-y-libro-electronico`](processes/conciliacion-fel-y-libro-electronico.md) — Conciliación FEL y Libro Electrónico (LET / IECV)

## Interacciones

- [Compras: Inventario → Compras → Proveedor → Inventario → Finanzas y Facturación](../../interactions/flows/compras.md)
- [Reportería: todos → Analítica → grupo de WhatsApp](../../interactions/flows/reporteria.md)

## Pendientes

- PENDIENTE: Alcance futuro de FEL (solo lectura o también emisión, decisión 11).
- PENDIENTE: Flujo de 2FA/captcha del portal SAT (decisión 14).

## Fuentes

- REQ 2.1, 3.3, 4.k, Anexo A, RF-08
- GUIA 1.6.14, 2.2 paso 13, 3.2, 3.3
- PERFIL-Facturacion
- CONV-Facturacion
