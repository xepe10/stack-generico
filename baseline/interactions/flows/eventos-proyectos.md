# Eventos/Proyectos: Ventas/CRM → Proyectos → Compras, Inventario, Operaciones y RRHH → Caja/Finanzas

- **Versión:** v0.2.0
- **Estado de cada paso:** «Respaldado» sale de una fuente concreta; «Propuesta» no corre hoy ni está decidido.

De la cotización al cobro de un evento privado o proyecto. Las tablas y funciones existen en `crm` y `pos`; los pedidos de Proyectos a Compras, Inventario, Operaciones y RRHH no están descritos en ninguna fuente y van como propuesta.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    autonumber
    participant CL as Cliente del evento
    participant V as Ventas
    participant D as Dueño
    participant PJ as Proyectos (Eventos)
    participant CO as Compras
    participant I as Inventario
    participant O as Operaciones
    participant RH as RRHH
    participant C as Caja/POS
    participant F as Finanzas y Contabilidad
    CL->>V: Solicitud
    V->>V: Cotización (descuento con aprobación)
    V->>D: crm_quote_discount (si aplica)
    CL-->>V: Acepta
    V->>V: Orden de venta y calendario de cobros
    V->>PJ: Orden de venta confirmada
    PJ->>PJ: crm.create_engagement / pos.events
    PJ->>CO: Insumos del evento (propuesta)
    PJ->>I: Reserva/salida de inventario (propuesta)
    PJ->>O: Turnos y piso del evento (propuesta)
    PJ->>RH: Personal asignado (lee hr.employees)
    PJ->>F: Costos directos ligados a DTE vigente
    PJ->>D: crm_staff_payout
    CL->>V: Anticipo / pago
    V->>F: Cobro registrado y contabilizado
    C-->>V: Venta en el POS el día del evento (propuesta)
    PJ->>F: Reconocer ingreso al cerrar
```

## Pasos

| # | De | A | Datos | Disparador | Salida | Estado | Fuente |
|---|---|---|---|---|---|---|---|
| 1 | Cliente | Ventas | Solicitud del evento o proyecto | Contacto del cliente | Prospecto o cotización | Respaldado | REQ 4.k; ESQ erp_11 |
| 2 | Ventas | Dueño | Descuento | Cotización con descuento | Aprobación `crm_quote_discount` | Respaldado | ESQ erp_01 |
| 3 | Ventas | Proyectos | Orden de venta y calendario de cobros | Cotización aceptada | Orden `confirmed` | Respaldado | REQ 4.k notas; ESQ erp_11 (crm.create_sales_order) |
| 4 | Proyectos | (propia) | Ejecución (`crm.engagements`) y evento (`pos.events`) | Orden confirmada | Ejecución planificada | Respaldado | ESQ erp_11 (create_engagement, sync_pos_event) |
| 5 | Proyectos | Compras | Insumos necesarios del evento | Evento confirmado | Orden de compra | **Propuesta** | Sin fuente; propuesta |
| 6 | Proyectos | Inventario | Productos a usar | Evento confirmado | Salida de inventario | **Propuesta** | Sin fuente; propuesta |
| 7 | Proyectos | Operaciones | Fecha, horario, salón/mesas | Evento confirmado | Turnos y piso | **Propuesta** | Sin fuente; propuesta |
| 8 | Proyectos | RRHH | Personal asignado (lectura de `hr.employees`) | Evento confirmado | `crm.engagement_staff` | Respaldado | GUIA 1.6.10 (dependencia de empleados) |
| 9 | Proyectos | Finanzas y Contabilidad | Costos directos ligados a DTE recibido vigente | Gasto del evento | `crm.post_engagement_expense` | Respaldado | GUIA 1.6.10; ESQ erp_11 |
| 10 | Proyectos | Dueño | Pago al personal | Evento ejecutado | Aprobación `crm_staff_payout` | Respaldado | ESQ erp_01, erp_11 |
| 11 | Ventas | Finanzas y Contabilidad | Cobro del cliente | Pago recibido | `crm.record_customer_payment` / `post_customer_payment` | Respaldado | ESQ erp_11 |
| 12 | Caja/POS | Ventas/Proyectos | Ventas del evento en el POS | Día del evento | Venta ligada al evento | **Propuesta** | Sin fuente; propuesta |
| 13 | Proyectos | Finanzas y Contabilidad | Ingreso del evento | Evento cerrado | `crm.recognize_revenue` | Respaldado | ESQ erp_11 |

## Escalación

- Descuentos, pagos al personal y devoluciones → aprobación (`crm_quote_discount`, `crm_staff_payout`, `crm_customer_refund`).
- Costo sin DTE vigente → no se liga.
- Cobro vencido → Ventas (`crm.refresh_overdue`).

## Pendientes

- PENDIENTE: Pasos 5, 6, 7 y 12: no hay proceso en las fuentes.
- PENDIENTE: Calendario o agenda de eventos.
