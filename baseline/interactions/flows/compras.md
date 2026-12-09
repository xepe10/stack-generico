# Compras: Inventario → Compras → Proveedor → Inventario → Finanzas y Facturación

- **Versión:** v0.2.0
- **Estado de cada paso:** «Respaldado» sale de una fuente concreta; «Propuesta» no corre hoy ni está decidido.

Desde la alerta de mínimos hasta la cuenta por pagar. El reparto Compras/Inventario está decidido desde el 8/12/2026; en un cliente de referencia todavía no existe el agente de Compras.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    autonumber
    participant I as Inventario
    participant CO as Compras
    participant D as Dueño
    participant PR as Proveedor
    participant FA as Facturación
    participant F as Finanzas y Contabilidad
    I->>CO: Alerta: SKU, existencia, mínimo
    CO->>CO: Propuesta de pedido (y presupuesto)
    CO->>D: ¿OK al pedido?
    D-->>CO: OK
    CO->>CO: inv.purchases draft → ordered
    CO->>PR: Orden de compra (con aprobación de envío)
    CO->>I: Orden pendiente de recibir
    PR->>I: Entrega de mercadería
    I->>I: Valida, received_date, status=received, inv.movements
    I-->>CO: Diferencias de recepción
    PR-->>FA: DTE recibido (SAT/certificador)
    FA->>FA: Registra DTE y vincula proveedor/compra
    FA->>F: DTE recibido vinculado
    F->>F: fin.bills (fel_document_id, purchase_id)
    F->>D: Pago con aprobación pay_bill
```

## Pasos

| # | De | A | Datos | Disparador | Salida | Estado | Fuente |
|---|---|---|---|---|---|---|---|
| 1 | Inventario | Compras | SKU, existencia, mínimo, proveedor por defecto | Producto bajo el mínimo | Alerta de reposición | Respaldado | RF-10; GUIA 1.6.4, 3.4 |
| 2 | Compras | (propia) | Propuesta por proveedor; presupuesto de compra | Alerta o revisión periódica | Propuesta | Respaldado | REQ 4.k (8/12/2026); MEM |
| 3 | Compras | Dueño | Propuesta | Propuesta lista | OK o cambios | Respaldado | PERFIL-Inventario (confirmación del dueño); RNF-10 |
| 4 | Compras | Proveedor | Orden de compra | OK del dueño | `inv.purchases` en `ordered`; envío con `send_external_message` | Respaldado | Anexo A; GUIA 1.6.5 (canal PENDIENTE) |
| 5 | Compras | Inventario | Orden pendiente de recibir | Orden `ordered` | Inventario espera la entrega | Respaldado | REQ 4.k (Inventario lleva órdenes pendientes de recibir) |
| 6 | Proveedor | Inventario | Mercadería | Entrega | Recepción | Respaldado | REQ 4.k |
| 7 | Inventario | (propia) / Compras | `received_date`, `status = received`, movimientos `purchase`; diferencias | Mercadería recibida | Inventario cargado | Respaldado | REQ 4.k notas; Anexo A |
| 8 | Facturación | Finanzas y Contabilidad; Compras | DTE recibido vinculado a proveedor (y a la compra con `inv.purchases.fel_document_id`) | DTE recibido en la ingesta diaria | DTE vinculado | Respaldado | RF-08; ESQ erp_03 |
| 9 | Finanzas y Contabilidad | Dueño | Cuenta por pagar (`fin.bills` con `fel_document_id`, `purchase_id`) | DTE vinculado | Pago con aprobación `pay_bill` | Respaldado | Anexo A; ESQ erp_04, erp_01 |
| 10 | Compras | (propia) | `inv.purchases.status = invoiced` | DTE vinculado | Orden cerrada | **Propuesta** | ESQ erp_03 (estado existe; ningún documento asigna el paso) |

## Escalación

- Sin OK del dueño, la orden no sale de `draft`.
- Diferencia de recepción → Compras y dueño.
- DTE sin proveedor conocido → Compras crea el proveedor marcado para revisión (GUIA 2.2 paso 11).
- Pago → siempre aprobación humana (RNF-10).

## Pendientes

- PENDIENTE: Canal de envío de órdenes a proveedores.
- PENDIENTE: Tabla de presupuestos de compra (brecha).
- PENDIENTE: Tabla de recepción separada (brecha).
- PENDIENTE: Quién marca `invoiced`.
