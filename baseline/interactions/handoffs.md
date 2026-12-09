# Entregas entre áreas (handoffs)

- **Versión:** v0.2.0

Cada entrega tiene un disparador, un dato y una salida. El detalle por flujo está en `flows/`.

## Personal → WhatsApp (cierre-de-dia, paso 1)

- **Disparador:** Fin del turno
- **Datos:** Foto o mensaje del corte
- **Salida:** Mensaje en el grupo de caja
- **Estado:** Respaldado
- **Fuente:** REQ 4.k flujos actuales; CONV-WhatsApp

## WhatsApp → Caja/POS (cierre-de-dia, paso 2)

- **Disparador:** Mensaje nuevo en el grupo con regla de ruteo
- **Datos:** Reenvío crudo: id, hora GT, remitente, texto, ruta de la media
- **Salida:** Evidencia en Caja
- **Estado:** Respaldado
- **Fuente:** routes/caja-nocturna.json; PERFIL-WhatsApp

## Caja/POS → Dueño (cierre-de-dia, paso 4)

- **Disparador:** Diferencia sobre `caja.umbral_diferencia`
- **Datos:** Diferencia contra el umbral y contra el sistema del POS
- **Salida:** Aviso; `cash_difference`
- **Estado:** Respaldado
- **Fuente:** RF-05; GUIA 3.2; CONV-Caja

## Caja/POS → Analítica (cierre-de-dia, paso 5)

- **Disparador:** Cierre registrado
- **Datos:** Venta total del día
- **Salida:** Venta disponible para el lote
- **Estado:** Respaldado
- **Fuente:** REQ 4.k (Caja → Analítica); CONV-Caja

## Caja/POS → Bancos (cierre-de-dia, paso 6)

- **Disparador:** Cierre registrado
- **Datos:** Lotes de tarjeta: número, terminal, bruto
- **Salida:** Solicitud de LIQ
- **Estado:** Respaldado
- **Fuente:** PERFIL-Bancos; CONV-Caja; CONV-Bancos

## Bancos → Dueño (cierre-de-dia, paso 7)

- **Disparador:** LIQ visibles en el banco (día siguiente)
- **Datos:** LIQ ubicadas, cruce por lote, retención
- **Salida:** Solicitud de OK (`post_card_settlement`)
- **Estado:** Respaldado
- **Fuente:** REQ 2.1; CONV-Bancos; MEM

## Bancos → Caja/POS (cierre-de-dia, paso 8)

- **Disparador:** OK del dueño
- **Datos:** Referencia, neto y retención por lote
- **Salida:** Tarjeta asentada en tesorería
- **Estado:** Respaldado
- **Fuente:** CONV-Bancos; CONV-Caja

## Bancos → (propia) y Dueño (cierre-de-dia, paso 9)

- **Disparador:** Rutina nocturna
- **Datos:** Movimientos nuevos, saldos por cuenta, pendientes
- **Salida:** Conciliación; pendientes por clasificar
- **Estado:** Respaldado
- **Fuente:** RF-06; PERFIL-Bancos; CONV-Bancos

## Bancos → Finanzas y Contabilidad (cierre-de-dia, paso 10)

- **Disparador:** Conciliación terminada
- **Datos:** Conciliación y movimientos para el libro de caja
- **Salida:** Libro de caja al día
- **Estado:** Propuesta
- **Fuente:** Anexo A (fin.transactions de Finanzas); no corre hoy en un cliente de referencia

## Inventario → Analítica (cierre-de-dia, paso 11)

- **Disparador:** Rutina diaria tras la carga de ajustes/conteo
- **Datos:** Consumo al costo de la noche (familia licor)
- **Salida:** Consumo disponible para el lote
- **Estado:** Respaldado
- **Fuente:** REQ 4.k (Inventario → Analítica); CONV-Inventario

## Inventario → Grupo Inventario / Alertas (cierre-de-dia, paso 12)

- **Disparador:** Filtro vacío o conteo faltante
- **Datos:** Aviso de conteo no hecho
- **Salida:** Aviso al grupo
- **Estado:** Propuesta
- **Fuente:** OFERTA (resultado 2, grupos)

## CEO → Analítica (cierre-de-dia, paso 13)

- **Disparador:** Día y hora del lote
- **Datos:** Periodo del lote
- **Salida:** Solicitud
- **Estado:** Respaldado
- **Fuente:** CONV-Analitica

## Analítica → CEO → Dueño (cierre-de-dia, paso 14)

- **Disparador:** Solicitud del CEO
- **Datos:** Venta total y licor al costo por día, FALTA marcados
- **Salida:** Lote al dueño
- **Estado:** Respaldado
- **Fuente:** REQ 2.1, 4.k; CONV-Analitica

## Inventario → Compras (compras, paso 1)

- **Disparador:** Producto bajo el mínimo
- **Datos:** SKU, existencia, mínimo, proveedor por defecto
- **Salida:** Alerta de reposición
- **Estado:** Respaldado
- **Fuente:** RF-10; GUIA 1.6.4, 3.4

## Compras → Dueño (compras, paso 3)

- **Disparador:** Propuesta lista
- **Datos:** Propuesta
- **Salida:** OK o cambios
- **Estado:** Respaldado
- **Fuente:** PERFIL-Inventario (confirmación del dueño); RNF-10

## Compras → Proveedor (compras, paso 4)

- **Disparador:** OK del dueño
- **Datos:** Orden de compra
- **Salida:** `inv.purchases` en `ordered`; envío con `send_external_message`
- **Estado:** Respaldado
- **Fuente:** Anexo A; GUIA 1.6.5 (canal PENDIENTE)

## Compras → Inventario (compras, paso 5)

- **Disparador:** Orden `ordered`
- **Datos:** Orden pendiente de recibir
- **Salida:** Inventario espera la entrega
- **Estado:** Respaldado
- **Fuente:** REQ 4.k (Inventario lleva órdenes pendientes de recibir)

## Proveedor → Inventario (compras, paso 6)

- **Disparador:** Entrega
- **Datos:** Mercadería
- **Salida:** Recepción
- **Estado:** Respaldado
- **Fuente:** REQ 4.k

## Inventario → (propia) / Compras (compras, paso 7)

- **Disparador:** Mercadería recibida
- **Datos:** `received_date`, `status = received`, movimientos `purchase`; diferencias
- **Salida:** Inventario cargado
- **Estado:** Respaldado
- **Fuente:** REQ 4.k notas; Anexo A

## Facturación → Finanzas y Contabilidad; Compras (compras, paso 8)

- **Disparador:** DTE recibido en la ingesta diaria
- **Datos:** DTE recibido vinculado a proveedor (y a la compra con `inv.purchases.fel_document_id`)
- **Salida:** DTE vinculado
- **Estado:** Respaldado
- **Fuente:** RF-08; ESQ erp_03

## Finanzas y Contabilidad → Dueño (compras, paso 9)

- **Disparador:** DTE vinculado
- **Datos:** Cuenta por pagar (`fin.bills` con `fel_document_id`, `purchase_id`)
- **Salida:** Pago con aprobación `pay_bill`
- **Estado:** Respaldado
- **Fuente:** Anexo A; ESQ erp_04, erp_01

## Cliente → Ventas (eventos-proyectos, paso 1)

- **Disparador:** Contacto del cliente
- **Datos:** Solicitud del evento o proyecto
- **Salida:** Prospecto o cotización
- **Estado:** Respaldado
- **Fuente:** REQ 4.k; ESQ erp_11

## Ventas → Dueño (eventos-proyectos, paso 2)

- **Disparador:** Cotización con descuento
- **Datos:** Descuento
- **Salida:** Aprobación `crm_quote_discount`
- **Estado:** Respaldado
- **Fuente:** ESQ erp_01

## Ventas → Proyectos (eventos-proyectos, paso 3)

- **Disparador:** Cotización aceptada
- **Datos:** Orden de venta y calendario de cobros
- **Salida:** Orden `confirmed`
- **Estado:** Respaldado
- **Fuente:** REQ 4.k notas; ESQ erp_11 (crm.create_sales_order)

## Proyectos → Compras (eventos-proyectos, paso 5)

- **Disparador:** Evento confirmado
- **Datos:** Insumos necesarios del evento
- **Salida:** Orden de compra
- **Estado:** Propuesta
- **Fuente:** Sin fuente; propuesta

## Proyectos → Inventario (eventos-proyectos, paso 6)

- **Disparador:** Evento confirmado
- **Datos:** Productos a usar
- **Salida:** Salida de inventario
- **Estado:** Propuesta
- **Fuente:** Sin fuente; propuesta

## Proyectos → Operaciones (eventos-proyectos, paso 7)

- **Disparador:** Evento confirmado
- **Datos:** Fecha, horario, salón/mesas
- **Salida:** Turnos y piso
- **Estado:** Propuesta
- **Fuente:** Sin fuente; propuesta

## Proyectos → RRHH (eventos-proyectos, paso 8)

- **Disparador:** Evento confirmado
- **Datos:** Personal asignado (lectura de `hr.employees`)
- **Salida:** `crm.engagement_staff`
- **Estado:** Respaldado
- **Fuente:** GUIA 1.6.10 (dependencia de empleados)

## Proyectos → Finanzas y Contabilidad (eventos-proyectos, paso 9)

- **Disparador:** Gasto del evento
- **Datos:** Costos directos ligados a DTE recibido vigente
- **Salida:** `crm.post_engagement_expense`
- **Estado:** Respaldado
- **Fuente:** GUIA 1.6.10; ESQ erp_11

## Proyectos → Dueño (eventos-proyectos, paso 10)

- **Disparador:** Evento ejecutado
- **Datos:** Pago al personal
- **Salida:** Aprobación `crm_staff_payout`
- **Estado:** Respaldado
- **Fuente:** ESQ erp_01, erp_11

## Ventas → Finanzas y Contabilidad (eventos-proyectos, paso 11)

- **Disparador:** Pago recibido
- **Datos:** Cobro del cliente
- **Salida:** `crm.record_customer_payment` / `post_customer_payment`
- **Estado:** Respaldado
- **Fuente:** ESQ erp_11

## Caja/POS → Ventas/Proyectos (eventos-proyectos, paso 12)

- **Disparador:** Día del evento
- **Datos:** Ventas del evento en el POS
- **Salida:** Venta ligada al evento
- **Estado:** Propuesta
- **Fuente:** Sin fuente; propuesta

## Proyectos → Finanzas y Contabilidad (eventos-proyectos, paso 13)

- **Disparador:** Evento cerrado
- **Datos:** Ingreso del evento
- **Salida:** `crm.recognize_revenue`
- **Estado:** Respaldado
- **Fuente:** ESQ erp_11

## Caja/POS → Analítica (reporteria, paso 1)

- **Disparador:** Cierre registrado
- **Datos:** Venta total por día
- **Salida:** Dato disponible
- **Estado:** Respaldado
- **Fuente:** REQ 4.k; CONV-Caja

## Inventario → Analítica (reporteria, paso 2)

- **Disparador:** Consumo calculado
- **Datos:** Licor al costo por día
- **Salida:** Dato disponible
- **Estado:** Respaldado
- **Fuente:** REQ 4.k; CONV-Inventario

## Bancos, Facturación, Finanzas → Analítica (reporteria, paso 3)

- **Disparador:** Siempre (solo lectura)
- **Datos:** Lectura de `bank`, `fel`, `fin`, `acct` por vistas
- **Salida:** Vistas de `analytics`
- **Estado:** Respaldado
- **Fuente:** Anexo A (Analítica lector)

## CEO → Analítica (reporteria, paso 4)

- **Disparador:** Día y hora del lote
- **Datos:** Periodo del lote
- **Salida:** Solicitud
- **Estado:** Respaldado
- **Fuente:** CONV-Analitica

## Analítica → CEO → Dueño (reporteria, paso 5)

- **Disparador:** Solicitud
- **Datos:** Cifras por día con faltantes
- **Salida:** Lote
- **Estado:** Respaldado
- **Fuente:** REQ 2.1; CONV-Analitica

## Analítica → WhatsApp → Grupo Reportes / Gerencia (reporteria, paso 6)

- **Disparador:** Diario (hora por definir)
- **Datos:** Venta del día, costo de insumos, % de uso del licor
- **Salida:** Mensaje en el grupo
- **Estado:** Propuesta
- **Fuente:** OFERTA (resultado 3 y grupos)

## Dueño → Analítica (reporteria, paso 7)

- **Disparador:** Consulta
- **Datos:** Pregunta en lenguaje normal
- **Salida:** Respuesta
- **Estado:** Propuesta
- **Fuente:** OFERTA («Cuando usted lo necesite»); RF-20
