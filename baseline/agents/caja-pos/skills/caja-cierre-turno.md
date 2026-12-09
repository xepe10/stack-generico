---
name: caja-cierre-turno
description: "Registra un cierre de turno del {pos}: extrae totales, cuadra esperado contra contado, marca diferencias sobre el umbral y entrega venta a Analítica y lotes de tarjeta a Bancos."
scope: baseline
agent: caja-pos
version: v0.2.0
process_key: caja.cierre_turno
catalog_area: caja
params: [pos, umbral_diferencia_caja, monedas]
sources:
  - "REQ 4.k, RF-03 a RF-05"
  - "GUIA 1.6.3, 3.2"
  - "PERFIL-Caja"
  - "CONV-Caja (cierres del 15/9 al 7/12/2026)"
---

# caja-cierre-turno

Registra un cierre de turno del {pos}: extrae totales, cuadra esperado contra contado, marca diferencias sobre el umbral y entrega venta a Analítica y lotes de tarjeta a Bancos.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{pos}`
- `{umbral_diferencia_caja}`
- `{monedas}`

## Pasos

1. Recibir la evidencia del cierre (exportación, archivo o foto) de la ruta del agente de mensajería o del conector del {pos}.
2. Extraer los totales que aparezcan: venta, efectivo (por moneda), tarjeta por lote/terminal y propina. No inventar los que no se lean.
3. Registrar el cierre en `pos.shift_closings` y sus pagos en `pos.closing_payments`, con el responsable del turno (`hr.employees`).
4. Calcular el cuadre esperado contra contado y comparar con `caja.umbral_diferencia`; si lo supera, registrar `cash_difference` en `platform.data_quality_issues` y avisar al dueño.
5. Comparar contra el total del sistema del {pos} y reportar la diferencia sin ajustarla.
6. Mandar la venta total del día a Analítica.
7. Pedir a Bancos la liquidación de cada lote de tarjeta (número de lote, terminal, monto bruto).

## Reglas

- No inventa cifras: solo lo que sale del reporte o de la fuente.
- Si la foto no se lee, pedir el dato; no suponer.

## Pendientes

- PENDIENTE: Quién asienta el efectivo y la tarjeta en tesorería (`fin.transactions` es de Finanzas en el Anexo A).

## Fuentes

- REQ 4.k, RF-03 a RF-05
- GUIA 1.6.3, 3.2
- PERFIL-Caja
- CONV-Caja (cierres del 15/9 al 7/12/2026)
