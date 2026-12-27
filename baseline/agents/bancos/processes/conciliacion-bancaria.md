# Conciliación bancaria diaria

- **Agente dueño:** Bancos (soporte de Finanzas y Contabilidad) (`bancos`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico)
- **Skills que usa:** `bancos-conciliacion-diaria`

## Disparador

Rutina diaria del cliente (en un cliente de referencia, cada noche).

## Entradas

- Movimientos del {banco}
- Libro de tesorería

## Pasos

1. Leer movimientos.
2. Registrar nuevos sin duplicar, categorizados.
3. Dejar pendientes los no identificados y preguntar.
4. Comparar saldos por cuenta.
5. Aplicar la estructura de conciliación formal (`baseline/templates/guatemala/formato-conciliacion-bancaria-y-caja-chica.md`, Plantilla 57): Saldo según banco (+) depósitos en tránsito (−) cheques en circulación = Saldo ajustado banco; Saldo libros (+) notas de crédito (−) cargos/comisiones bancarias no registrados = Saldo ajustado libros (diferencia Q0.00). Registrar partidas conciliatorias y pasar comisiones/cargos a `finanzas-contabilidad`.
6. Reportar al dueño.

## Salidas

- Conciliación del día
- Pendientes por clasificar

## Tablas

- `bank.movements`
- `bank.statements`
- `bank.balance_snapshots`
- `fin.reconciliations`
- `fin.reconciliation_items`

## A quién entrega

- Dueño: resultado y pendientes
- Finanzas: conciliación disponible

## Escalación

- Login con 2FA → `needs_human` (`login_2fa`).
- Descuadre sin explicación → dueño.

## Pendientes

- Sin pendientes registrados.

## Fuentes

- REQ RF-06, RF-07
- PERFIL-Bancos
- CONV-Bancos
- Kit Contable Guatemala 2026 (Plantilla 57)
