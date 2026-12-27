# Formatos de Conciliación Bancaria, Cuadre de Caja y Caja Chica

Basado en las Plantillas 57, 58 y 69 del Kit Contable Guatemala (2026).

## 1. Conciliación Bancaria (Plantilla 57 — agente `bancos`)

- **Saldo según estado de cuenta del banco**
  - `(+)` Depósitos en tránsito
  - `(−)` Cheques en circulación
  - `=` **Saldo ajustado según banco**
- **Saldo según libros contables**
  - `(+)` Notas de crédito / intereses bancarios no registrados
  - `(−)` Cargos bancarios / comisiones / notas de débito no registrados
  - `=` **Saldo ajustado según libros**
- **Partidas conciliatorias:** Fecha | Tipo de partida | Documento / Cheque | Descripción | Monto.
- **Regla:** Saldo ajustado según banco debe igualar Saldo ajustado según libros (diferencia Q0.00).

## 2. Ventas Diarias y Cuadre de Caja (Plantilla 69 — agente `caja-pos`)

- **Columnas de cierre:** Fecha | Turno | Ventas efectivo | Ventas tarjeta (por terminal/lote) | Transferencias | Otros medios | Total ventas POS | Efectivo contado | Diferencia de caja | Observaciones.
- **Regla:** Si la diferencia supera el umbral `caja.umbral_diferencia`, escalar inmediatamente al dueño.

## 3. Caja Chica y Liquidación para Reposición (Plantilla 58 — agente `finanzas-contabilidad`)

- **Parámetros:** Responsable del fondo | Monto del fondo fijo | Nivel mínimo de reposición | Tasa IVA (12%).
- **Registro de vales:** Fecha | No. vale | Descripción | Proveedor | Tipo documento (FEL / Vale / Recibo) | Cuenta de gasto | Monto total | IVA recuperable | Gasto sin IVA.
- **Control:** `Saldo disponible = Fondo fijo − Total gastado`. Solicitar reposición (con aprobación de pago) cuando el saldo baje del mínimo definido.
