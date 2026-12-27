# Prestaciones laborales, IGSS, MINTRAB y liquidación

- **Agente dueño:** Recursos Humanos (RRHH) (`rrhh`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `rrhh-prestaciones-igss-y-liquidacion`, `rrhh-expediente`
- **Referencia:** `baseline/processes/calendario-fiscal-gt.md`, `baseline/templates/guatemala/formato-planilla-y-igss.csv`

## Disparador

- Alta del primer trabajador (inscripción patronal IGSS) o de cada nuevo trabajador (DRPT-59).
- Fechas legales de prestaciones: Bono 14 (15 de julio), Aguinaldo (15 de diciembre y 31 de enero), Liquidación anual ISR asalariados e Informe del Empleador MINTRAB (inicio de año).
- Retiro o despido de un trabajador (liquidación laboral / finiquito).

## Entradas

- Historial salarial, fechas de ingreso/retiro y vacaciones gozadas (`hr.employees`, `hr.payroll_lines`)
- Planilla del IVA presentada por cada empleado (crédito máximo Q12,000, Art. 72 Decreto 10-2012)

## Pasos

1. **Inscripción patronal y altas (Guía 04):**
   - Al contratar primeros trabajadores: inscripción patronal gratuita en IGSS (formulario DRPT-001 + DPI, NIT, patente, planilla, constancia de Perito Contador).
   - Registrar cada afiliado (formulario DRPT-59) y firmas patronales para certificados de trabajo (DR-301 y DR-302).
   - Si alcanza 10 o más trabajadores: autorizar Libro de Salarios ante MINTRAB.
2. **Bono 14 (Decreto 42-92 — pagar a más tardar 15 de julio):**
   - Período del 1 de julio al 30 de junio; cálculo proporcional: `Salario promedio mensual × (días laborados en el período / 365)`.
3. **Aguinaldo (Decreto 76-78):**
   - Período del 1 de diciembre al 30 de noviembre; cálculo proporcional igual al Bono 14.
   - Pago: 50% a más tardar el 15 de diciembre y 50% en la segunda quincena de enero (a más tardar 31 de enero).
4. **Control de Vacaciones (Código de Trabajo Art. 130):**
   - 15 días hábiles por cada año de servicio; mantener saldo de días ganados, gozados y pendientes.
5. **Liquidación laboral / finiquito (Plantillas 48 y 49):**
   - Calcular salario pendiente, vacaciones pendientes, aguinaldo proporcional y Bono 14 proporcional.
   - En despido injustificado: agregar **indemnización** (Art. 82 Código de Trabajo: 1 salario promedio de los últimos 6 meses por cada año trabajado, proporcional por días).
   - Pedir aprobación al dueño antes de pagar y recabar finiquito firmado.
6. **Obligaciones anuales de inicio de año:**
   - **Liquidación anual de ISR asalariados** (Plantillas 17, 22 y 73): aplicar planilla de IVA del empleado (máx. Q12,000), entregar constancia y coordinar devolución o ajuste con `finanzas-contabilidad`.
   - **Informe del Empleador al MINTRAB** (anual `[por confirmar fecha límite del año en curso]`).

## Salidas

- Cálculos de Bono 14, Aguinaldo, Vacaciones, Liquidación/Finiquito e ISR anual asalariados
- Solicitudes de aprobación de pago al dueño y entrega de totales a `finanzas-contabilidad`

## Tablas

- `hr.employees`
- `hr.payroll_runs`
- `hr.payroll_lines`

## A quién entrega

- Finanzas y Contabilidad: montos a provisionar, pagar y reportar en SAT-1331
- Dueño: aprobaciones de pago (`payroll_payment`)

## Fuentes

- Kit Contable Guatemala 2026: Plantillas 17, 22, 44–49, 52, 73 y Guía 04 (IGSS y MINTRAB).
- Código de Trabajo (Decreto 1441), Ley Orgánica del IGSS (Decreto 295), Decreto 42-92 (Bono 14), Decreto 76-78 (Aguinaldo), Decreto 10-2012 y Decreto 13-2026.
