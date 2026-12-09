# Ingesta diaria de DTE

- **Agente dueño:** Facturación (soporte de Finanzas y Contabilidad) (`facturacion`)
- **Versión:** v0.2.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `facturacion-ingesta-dte`

## Disparador

Rutina diaria del cliente (en un cliente de referencia, por la mañana).

## Entradas

- XML de DTE emitidos y recibidos

## Pasos

1. Descargar.
2. Registrar sin duplicar.
3. Marcar anuladas.
4. Vincular recibidos a proveedores y emitidos a ventas.
5. Avisar a Compras y Finanzas de los recibidos.

## Salidas

- DTE registrados y vinculados

## Tablas

- `fel.documents`
- `fel.document_lines`
- `fel.withholdings`

## A quién entrega

- Finanzas: DTE recibidos para cuentas por pagar
- Compras: DTE de sus órdenes
- Analítica: por vistas

## Escalación

- Captcha o 2FA → `needs_human` y aviso al dueño.
- Diferencia contra POS → `fel_pos_mismatch`.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ RF-08
- PERFIL-Facturacion
- CONV-Facturacion
