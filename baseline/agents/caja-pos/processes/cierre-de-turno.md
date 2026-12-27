# Cierre de turno

- **Agente dueño:** Caja/POS (`caja-pos`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `caja-cierre-turno`

## Disparador

Llega la evidencia del cierre (foto, archivo o exportación del {pos}).

## Entradas

- Evidencia del cierre
- Total del sistema del {pos}
- Umbral `caja.umbral_diferencia`

## Pasos

1. Extraer totales.
2. Registrar cierre y pagos.
3. Cuadrar por medio de pago (efectivo, tarjeta por terminal/lote, transferencias, otros) según `baseline/templates/guatemala/formato-conciliacion-bancaria-y-caja-chica.md` (Plantilla 69) y comparar la diferencia contra el umbral. Si hubo gastos pagados con fondo de caja chica, enviar los vales/FEL a `finanzas-contabilidad` para su liquidación (Plantilla 58).
4. Comparar con el sistema del {pos}.
5. Entregar venta a Analítica.
6. Pedir LIQ de cada lote a Bancos.
7. Reportar al dueño.

## Salidas

- Cierre registrado
- Diferencias reportadas
- Solicitud de LIQ a Bancos

## Tablas

- `pos.shift_closings`
- `pos.closing_payments`
- `pos.card_batches`
- `platform.data_quality_issues`

## A quién entrega

- Analítica: venta total del día
- Bancos: lotes de tarjeta (lote, terminal, bruto)

## Escalación

- Diferencia sobre el umbral → dueño (`cash_difference`).
- Foto ilegible → pedir el dato.
- Cambios de flujo o permisos → CEO.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ RF-03 a RF-05, 4.k
- PERFIL-Caja
- CONV-Caja
- Kit Contable Guatemala 2026 (Plantillas 58 y 69)
