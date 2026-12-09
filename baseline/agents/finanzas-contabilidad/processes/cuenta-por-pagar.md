# Cuenta por pagar desde compra y DTE recibido

- **Agente dueño:** Finanzas y Contabilidad (`finanzas-contabilidad`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `finanzas-cuentas-por-pagar`

## Disparador

Facturación avisa de un DTE recibido vinculado a un proveedor (o a una compra).

## Entradas

- DTE recibido
- Compra recibida (si aplica)

## Pasos

1. Crear `fin.bills` ligada al DTE y a la compra.
2. Seguir el vencimiento.
3. Pagar con aprobación `pay_bill`.

## Salidas

- Cuenta por pagar abierta / pagada

## Tablas

- `fin.bills`
- `fin.bill_payments`

## A quién entrega

- Dueño: aprobación de pago
- Bancos: el pago aparece en la conciliación

## Escalación

- Pago sin aprobación → no se ejecuta (RNF-10).

## Pendientes

- PENDIENTE: Disparador exacto (DTE o recepción).

## Fuentes

- REQ 4.k, Anexo A
- ESQ erp_04
