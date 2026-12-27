# Checklist de Cierre Mensual y Conciliación Libros vs. Declaración

Basado en las Plantillas 85 y 89 del Kit Contable Guatemala (2026).

## Secuencia de cierre mensual por empresa

| Paso | Tarea | Agente responsable | Verificación / Salida |
|---|---|---|---|
| 1 | Recibir y validar documentos del mes (DTE emitidos/recibidos, estados de cuenta, vales de caja chica, cierres de turno) | `facturacion`, `bancos`, `caja-pos` | Documentación completa del período |
| 2 | Registrar y clasificar compras (FEL recibidos + facturas especiales FESP + gastos no deducibles) | `facturacion` → `finanzas-contabilidad` | Libro de Compras cuadrado |
| 3 | Registrar y validar ventas (FEL emitidos vs. POS / cierres de turno; excluir anulados) | `facturacion` + `caja-pos` | Libro de Ventas cuadrado |
| 4 | Conciliar FEL (Visor IVA SAT) vs. Libros de Compras y Ventas | `facturacion` | 0 documentos faltantes o con diferencia de monto |
| 5 | Conciliar bancos (saldo banco + depósitos en tránsito − cheques en circulación = saldo libros) y liquidar caja chica | `bancos` + `finanzas-contabilidad` | Conciliación bancaria cuadrada y partidas identificadas |
| 6 | Generar pólizas de depreciación (Art. 28), provisiones laborales (Bono 14, aguinaldo, vacaciones, indemnización) y ajustes | `finanzas-contabilidad` | Libro Diario y Balanza de Comprobación cuadrados |
| 7 | Preparar y aprobar Planilla mensual + Planilla IGSS/IRTRA/INTECAP + retención ISR asalariados | `rrhh` → aprobación dueño | Planilla aprobada y boletas emitidas |
| 8 | Conciliar Libros vs. Declaraciones (IVA débito/crédito/remanente/retenciones; ISR base/retenciones) | `finanzas-contabilidad` | Diferencia Q0.00 entre libros y formulario borrador |
| 9 | Presentar declaraciones con aprobación del dueño (SAT-2237 o SAT-2046, SAT-1311 o SAT-1361, SAT-1331, SAT-1608 si aplica) | `finanzas-contabilidad` | Formularios presentados y boletas generadas |
| 10 | Ejecutar pagos aprobados (impuestos, IGSS, proveedores) y archivar comprobantes | `finanzas-contabilidad` | Comprobantes archivados; cierre del período contable |
| 11 | Entregar resumen gerencial y estados financieros del mes al dueño | `finanzas-contabilidad` / `analitica` | Estado de Resultados, Balance, Flujo y KPIs |

## Control de conciliación Libros vs. Declaración (Plantilla 85)

- **IVA:** Comparar total ventas gravadas, débito fiscal, compras gravadas, crédito fiscal, remanente del mes anterior y retenciones de IVA del Libro contra la hoja de trabajo SAT-2237 (o ingresos brutos contra SAT-2046). No presentar si hay diferencia sin explicar.
- **ISR:** Comparar ingresos facturados sin IVA y retenciones recibidas/practicadas del Libro contra SAT-1311 (Opcional Simplificado) o resultado contable/cierre parcial contra SAT-1361 (Utilidades) y constancias contra SAT-1331.
