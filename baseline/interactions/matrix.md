# Matriz de interacciones: quién le pasa qué a quién

- **Versión:** v0.2.0
- **Regla:** cada dato lo escribe solo su agente dueño (matriz agente-tablas); entre agentes se pasan avisos, solicitudes y datos de lectura, nunca escrituras en tablas ajenas [REQ 4.k, RNF-25].

## Flujos documentados hoy en un cliente de referencia (REQ 4.k)

| Flujo | Qué se pasa |
|---|---|
| Personal del bar → WhatsApp | Fotos y mensajes de corte |
| WhatsApp → Caja | Fotos de corte de caja |
| Caja → Analítica | Ventas |
| Inventario → Analítica | Licor al costo |
| Bancos → {app_finanzas} | Puente banco→{app_finanzas} |
| Analítica → Barmin CEO → Dueño | Lotes de jueves y lunes (ventas y licor al costo) |
| Dueño ↔ Barmin CEO | Solicitudes y aprobaciones |

Además, de las conversaciones de los bots (CONV-Caja, CONV-Bancos): Caja → Bancos (lotes de tarjeta del cierre) y Bancos → Caja (LIQ con el OK del dueño).

## Todas las entregas de los flujos transversales

| Flujo | # | De | A | Qué | Estado |
|---|---|---|---|---|---|
| [cierre-de-dia](flows/cierre-de-dia.md) | 1 | Personal | WhatsApp | Foto o mensaje del corte | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 2 | WhatsApp | Caja/POS | Reenvío crudo: id, hora GT, remitente, texto, ruta de la media | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 4 | Caja/POS | Dueño | Diferencia contra el umbral y contra el sistema del POS | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 5 | Caja/POS | Analítica | Venta total del día | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 6 | Caja/POS | Bancos | Lotes de tarjeta: número, terminal, bruto | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 7 | Bancos | Dueño | LIQ ubicadas, cruce por lote, retención | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 8 | Bancos | Caja/POS | Referencia, neto y retención por lote | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 9 | Bancos | (propia) y Dueño | Movimientos nuevos, saldos por cuenta, pendientes | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 10 | Bancos | Finanzas y Contabilidad | Conciliación y movimientos para el libro de caja | **Propuesta** |
| [cierre-de-dia](flows/cierre-de-dia.md) | 11 | Inventario | Analítica | Consumo al costo de la noche (familia licor) | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 12 | Inventario | Grupo Inventario / Alertas | Aviso de conteo no hecho | **Propuesta** |
| [cierre-de-dia](flows/cierre-de-dia.md) | 13 | CEO | Analítica | Periodo del lote | Respaldado |
| [cierre-de-dia](flows/cierre-de-dia.md) | 14 | Analítica | CEO → Dueño | Venta total y licor al costo por día, FALTA marcados | Respaldado |
| [compras](flows/compras.md) | 1 | Inventario | Compras | SKU, existencia, mínimo, proveedor por defecto | Respaldado |
| [compras](flows/compras.md) | 3 | Compras | Dueño | Propuesta | Respaldado |
| [compras](flows/compras.md) | 4 | Compras | Proveedor | Orden de compra | Respaldado |
| [compras](flows/compras.md) | 5 | Compras | Inventario | Orden pendiente de recibir | Respaldado |
| [compras](flows/compras.md) | 6 | Proveedor | Inventario | Mercadería | Respaldado |
| [compras](flows/compras.md) | 7 | Inventario | (propia) / Compras | `received_date`, `status = received`, movimientos `purchase`; diferencias | Respaldado |
| [compras](flows/compras.md) | 8 | Facturación | Finanzas y Contabilidad; Compras | DTE recibido vinculado a proveedor (y a la compra con `inv.purchases.fel_document_id`) | Respaldado |
| [compras](flows/compras.md) | 9 | Finanzas y Contabilidad | Dueño | Cuenta por pagar (`fin.bills` con `fel_document_id`, `purchase_id`) | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 1 | Cliente | Ventas | Solicitud del evento o proyecto | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 2 | Ventas | Dueño | Descuento | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 3 | Ventas | Proyectos | Orden de venta y calendario de cobros | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 5 | Proyectos | Compras | Insumos necesarios del evento | **Propuesta** |
| [eventos-proyectos](flows/eventos-proyectos.md) | 6 | Proyectos | Inventario | Productos a usar | **Propuesta** |
| [eventos-proyectos](flows/eventos-proyectos.md) | 7 | Proyectos | Operaciones | Fecha, horario, salón/mesas | **Propuesta** |
| [eventos-proyectos](flows/eventos-proyectos.md) | 8 | Proyectos | RRHH | Personal asignado (lectura de `hr.employees`) | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 9 | Proyectos | Finanzas y Contabilidad | Costos directos ligados a DTE recibido vigente | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 10 | Proyectos | Dueño | Pago al personal | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 11 | Ventas | Finanzas y Contabilidad | Cobro del cliente | Respaldado |
| [eventos-proyectos](flows/eventos-proyectos.md) | 12 | Caja/POS | Ventas/Proyectos | Ventas del evento en el POS | **Propuesta** |
| [eventos-proyectos](flows/eventos-proyectos.md) | 13 | Proyectos | Finanzas y Contabilidad | Ingreso del evento | Respaldado |
| [reporteria](flows/reporteria.md) | 1 | Caja/POS | Analítica | Venta total por día | Respaldado |
| [reporteria](flows/reporteria.md) | 2 | Inventario | Analítica | Licor al costo por día | Respaldado |
| [reporteria](flows/reporteria.md) | 3 | Bancos, Facturación, Finanzas | Analítica | Lectura de `bank`, `fel`, `fin`, `acct` por vistas | Respaldado |
| [reporteria](flows/reporteria.md) | 4 | CEO | Analítica | Periodo del lote | Respaldado |
| [reporteria](flows/reporteria.md) | 5 | Analítica | CEO → Dueño | Cifras por día con faltantes | Respaldado |
| [reporteria](flows/reporteria.md) | 6 | Analítica | WhatsApp → Grupo Reportes / Gerencia | Venta del día, costo de insumos, % de uso del licor | **Propuesta** |
| [reporteria](flows/reporteria.md) | 7 | Dueño | Analítica | Pregunta en lenguaje normal | **Propuesta** |

## Escalación general

- Aprobación humana para mover dinero, enviar mensajes externos, contabilizar y corregir datos (RNF-10, RF-12) por `platform.approval_requests`.
- Conector que requiere intervención humana → `platform.connectors.status = needs_human` con su motivo y aviso al operador y al dueño (RF-14).
- Dato faltante → se reporta como faltante, nunca se inventa (RNF-09).
- Cambio de flujo, permisos, conectores nuevos o reglas de ruteo → CEO (perfiles de Caja, Inventario, Bancos y WhatsApp).

## Pendientes

- PENDIENTE: Forma de registrar los procesos de interacción por cliente (RF-39): en la cuenta de Grok Bot del cliente se propone `clients/<cliente>/client.yaml` → `interacciones`.
- PENDIENTE: Interlocución del cliente con los agentes (decisión 17).
