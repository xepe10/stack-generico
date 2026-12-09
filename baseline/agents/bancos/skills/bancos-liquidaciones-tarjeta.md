---
name: bancos-liquidaciones-tarjeta
description: "Ubica en el {banco} la liquidación (LIQ) de cada lote de tarjeta que pide Caja y la entrega con aprobación."
scope: baseline
agent: bancos
version: v0.2.0
process_key: bancos.liquidaciones
catalog_area: bancos
params: [banco, cuenta_liquidaciones]
sources:
  - "REQ 2.1 (LIQ POS pasan a Caja tras visto bueno), RF-07"
  - "GUIA 1.6.14"
  - "ESQ erp_03 (bank.card_settlements.status)"
  - "CONV-Bancos, CONV-Caja"
---

# bancos-liquidaciones-tarjeta

Ubica en el {banco} la liquidación (LIQ) de cada lote de tarjeta que pide Caja y la entrega con aprobación.

## Parámetros

Se toman de `clients/<cliente>/client.yaml` y de `platform.tenant_configs`; nunca se escriben en el skill (RNF-21).

- `{banco}`
- `{cuenta_liquidaciones}`

## Pasos

1. Recibir de Caja los lotes del cierre (lote, terminal, bruto).
2. Buscar en el {banco} las liquidaciones del día operativo; cruzar cada referencia con su lote por monto.
3. Calcular neto y retención (bruto − neto) y marcar las que salgan fuera de lo normal.
4. Pedir al dueño el OK para pasarlas a Caja (`post_card_settlement`).
5. Con el OK, entregar a Caja referencia, neto y retención por lote; registrar en `bank.card_settlements`.

## Pendientes

- PENDIENTE: Porcentaje de retención esperado por procesador (dato del cliente).

## Fuentes

- REQ 2.1 (LIQ POS pasan a Caja tras visto bueno), RF-07
- GUIA 1.6.14
- ESQ erp_03 (bank.card_settlements.status)
- CONV-Bancos, CONV-Caja
