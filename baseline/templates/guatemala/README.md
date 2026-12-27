# Plantillas genéricas de administración y contabilidad — Guatemala

Formatos genéricos (sin datos de clientes) derivados del **Kit Contable Guatemala (Edición 2026)** para uso de los agentes de la línea base Barmin. Ninguna plantilla contiene NITs, nombres ni montos de clientes reales.

> **Aviso importante:** Las tasas, deducciones y límites son parámetros editables con vigencia de referencia a diciembre de 2026 (incluye Decreto 13-2026 y Decreto 18-2026). Confirmar siempre en `portal.sat.gob.gt`, `igssgt.org` y `mintrabajo.gob.gt` antes de presentar declaraciones o pagar. Estas herramientas no sustituyen la revisión de un Contador Público y Auditor autorizado.

## Índice de plantillas en el repositorio

| Archivo | Propósito | Agente dueño | Plantillas fuente |
|---|---|---|---|
| `parametros-fiscales-laborales-gt.csv` | Tasas, deducciones, salarios mínimos, depreciaciones Art. 28 y bases legales 2026 | `finanzas-contabilidad` / `rrhh` | Sistema Contable GT (`Parametros`), 05, 10, 17, 25, 62 |
| `catalogo-cuentas-niif-pymes-gt.csv` | Catálogo de cuentas NIIF para las PYMES (Activo, Pasivo, Patrimonio, Ingresos, Costos, Gastos) | `finanzas-contabilidad` | 28, Sistema Contable GT (`Catalogo`) |
| `checklist-obligaciones-por-regimen.csv` | Matriz para activar obligaciones según perfil fiscal y laboral del cliente | `finanzas-contabilidad` / `legal-cumplimiento` | 61 |
| `checklist-cierre-mensual.md` | Lista de verificación de cierre mensual y conciliación Libros vs. Declaraciones | `finanzas-contabilidad` | 85, 89 |
| `formato-libros-iva-y-let-sat.csv` | Estructura de columnas para Libro de Compras, Libro de Ventas, Pequeño Contribuyente, Visor IVA DTE y carga LET/IECV | `facturacion` / `finanzas-contabilidad` | 01, 02, 03, 11, 86, 87 |
| `formato-planilla-y-igss.csv` | Estructura de columnas y fórmulas para Planilla mensual, IGSS, Bono 14, Aguinaldo, Vacaciones, Horas Extra y Libro de Salarios | `rrhh` | 43, 44, 45, 46, 47, 48, 49, 50, 52 |
| `formato-conciliacion-bancaria-y-caja-chica.md` | Formatos de Conciliación Bancaria, Cuadre de Caja diario y Liquidación de Caja Chica | `bancos` / `caja-pos` / `finanzas-contabilidad` | 57, 58, 69 |
| `formato-libro-actas-y-accionistas.csv` | Registro de accionistas/socios, movimientos de acciones y libro de actas | `ceo` | 88 |

## Referencia cruzada con el calendario de cumplimiento

- Ver `baseline/processes/calendario-fiscal-gt.md` para fechas límite, feriados nacionales y responsables por área.
