# Calendario Fiscal, Laboral y de Cumplimiento — Guatemala

- **Alcance:** línea base (genérico, adaptable a cualquier negocio en Guatemala)
- **Versión:** v0.3.0
- **Vigencia de referencia:** normativa conocida a diciembre de 2026 (incluye Decreto 13-2026 y Decreto 18-2026). Confirmar cada año en `portal.sat.gob.gt`, `igssgt.org` y `mintrabajo.gob.gt`.
- **Comunicación con el cliente:** explicar siempre fechas, montos y trámites en lenguaje cotidiano, sin tecnicismos innecesarios, y pedir aprobaciones antes de presentar o pagar.

## Regla de cálculo de plazos

- Los plazos expresados en **días hábiles** descuentan sábados, domingos y asuetos nacionales oficiales (más la feria titular del municipio donde opera el negocio).
- **Asuetos nacionales de referencia (2026–2027):** 1 de enero (Año Nuevo), Jueves/Viernes/Sábado Santo, 1 de mayo (Día del Trabajo), 30 de junio (Día del Ejército), 15 de septiembre (Independencia), 20 de octubre (Revolución), 1 de noviembre (Todos los Santos), 25 de diciembre (Navidad).
- Los vencimientos de declaraciones y pagos siempre se confirman con el calendario oficial vigente de la SAT y del IGSS.

## Matriz de obligaciones por frecuencia y agente dueño

| Frecuencia | Obligación | Formulario / Entidad | Plazo / Fecha límite de referencia | Base legal | Agente dueño |
|---|---|---|---|---|---|
| **Permanente** | Emisión de Factura Electrónica en Línea (FEL) | SAT / Certificador FEL | En cada venta o servicio (solicitar NIT cuando el cliente lo pida) | Decreto 27-92 (Ley del IVA) | `facturacion` |
| **Permanente** | Libro de Compras y Ventas habilitado + LET / IECV | SAT (Asiste Libros / Visor IVA) | Registro mensual al cierre del período | Decreto 27-92 Art. 37 Regl. y Art. 57 «D» | `facturacion` (ingesta/conciliación) + `finanzas-contabilidad` (cierre/declaración) |
| **Permanente** | Libros contables autorizados (Diario, Mayor, Inventarios, EEFF) | Registro Mercantil / SAT | Registro continuo; cierre mensual y anual | Código de Comercio, Decreto 2-70 | `finanzas-contabilidad` |
| **Permanente** | Libro de Salarios autorizado (si tiene ≥10 trabajadores) | MINTRAB | Registro mensual por trabajador | Código de Trabajo, Decreto 1441 | `rrhh` |
| **Por pago** | Constancias de retención de ISR a proveedores (Opcional Simplificado) | SAT (RetenISR) | Al momento del pago o acreditamiento (base > Q2,500; parámetro editable) | Decreto 10-2012 Arts. 43–49 | `finanzas-contabilidad` |
| **Por pago** | Facturas Especiales (FESP) — retención 12% IVA + 5% ISR `[por confirmar tasa según caso]` | SAT (FEL FESP) | Al adquirir bien/servicio de persona sin factura | Decreto 27-92 Art. 52; Decreto 10-2012 | `facturacion` (registro DTE) + `finanzas-contabilidad` (retención/entero) |
| **Por pago** | Retenciones de ISR a no residentes | SAT-1331 | Entero dentro de los primeros 10 días hábiles del mes siguiente `[por confirmar plazo por tipo de renta]` | Decreto 10-2012 | `finanzas-contabilidad` |
| **Por renta** | ISR sobre rentas de capital (alquileres, intereses, dividendos) | SAT-1321 | Dentro de los primeros 10 días hábiles del mes siguiente `[por confirmar]` | Decreto 10-2012 Arts. 92–93 | `finanzas-contabilidad` |
| **Quincenal / Mensual** | Retenciones de IVA practicadas (si es Agente de Retención) | SAT (RetenIVA) | Según categoría de agente de retención `[por confirmar periodicidad exacta por agente]` | Decreto 20-2006 | `finanzas-contabilidad` |
| **Mensual** | ISR mensual — Régimen Opcional Simplificado (5% hasta Q30,000; 7% excedente) | SAT-1311 | Primeros 10 días hábiles del mes siguiente (aprox. día 12–15) | Decreto 10-2012 Art. 44 | `finanzas-contabilidad` |
| **Mensual** | Retenciones de ISR a empleados y proveedores | SAT-1331 | Primeros 10 días hábiles del mes siguiente (aprox. día 12–15) | Decreto 10-2012 | `finanzas-contabilidad` (entero SAT) + `rrhh` (cálculo asalariados) |
| **Mensual** | Planilla y pago de cuotas IGSS (4.83% lab. / 10.67% pat.), IRTRA (1%) e INTECAP (1%) | IGSS (Planilla Electrónica) | A más tardar el día 20 del mes siguiente (o siguiente día hábil) | Decreto 295 (IGSS), Decreto 1528 (IRTRA), Decreto 17-72 (INTECAP) | `rrhh` (cálculo/planilla) + `finanzas-contabilidad` (pago con aprobación) |
| **Mensual** | IVA mensual — Régimen General (12%) | SAT-2237 | Último día hábil del mes siguiente | Decreto 27-92 Arts. 10, 14–19 | `finanzas-contabilidad` |
| **Mensual** | IVA mensual — Pequeño Contribuyente (5%; límite anual Q500,285 en 2026) | SAT-2046 | Último día hábil del mes siguiente | Decreto 27-92 Arts. 45–50 | `finanzas-contabilidad` |
| **Trimestral** | ISR trimestral — Régimen sobre Utilidades (25% cierre parcial u 8% renta estimada) | SAT-1361 | Primeros 10 días hábiles siguientes al trimestre (ene, abr, jul, oct) | Decreto 10-2012 Arts. 36, 38 | `finanzas-contabilidad` |
| **Trimestral** | Impuesto de Solidaridad (ISO — 1% anual / 4 sobre mayor entre activo neto o ingresos brutos) | SAT-1608 | Último día hábil del mes siguiente al trimestre (ene, abr, jul, oct) | Decreto 73-2008 Arts. 8, 11 | `finanzas-contabilidad` |
| **Trimestral** | IUSI — Impuesto Único sobre Inmuebles (si posee inmuebles comerciales) | Municipalidad | Trimestral (vivienda/mixto 0; comercial 3/6/9 por millar según Decreto 18-2026) | Decreto 15-98 Art. 11 (ref. Decreto 18-2026) | `finanzas-contabilidad` |
| **Anual** | Aguinaldo — segundo pago (50%) | Laboral | Segunda quincena de enero (a más tardar 31 de enero) | Decreto 76-78 | `rrhh` + `finanzas-contabilidad` |
| **Anual** | Liquidación anual ISR asalariados + Planilla de IVA (hasta Q12,000 crédito) | SAT | Inicio de año (enero–febrero) `[por confirmar fecha exacta de entrega de constancia]` | Decreto 10-2012 Art. 72; Decreto 13-2026 | `rrhh` + `finanzas-contabilidad` |
| **Anual** | Informe del Empleador | MINTRAB | Anual (enero–febrero) `[por confirmar fecha límite del año en curso]` | Código de Trabajo, Decreto 1441 | `rrhh` |
| **Anual** | Declaración Anual de ISR — Régimen sobre Utilidades (y declaración informativa Opcional Simplificado) | SAT-1411 / SAT | A más tardar 31 de marzo | Decreto 10-2012 Arts. 36, 43–49 | `finanzas-contabilidad` |
| **Anual** | Estados Financieros Auditados (si aplica por nivel de ingresos / agente) | SAT / CPA | Junto con declaración anual (31 de marzo) | Código de Comercio / Decreto 10-2012 | `finanzas-contabilidad` |
| **Anual** | Bono 14 (período 1 jul – 30 jun) | Laboral | A más tardar 15 de julio | Decreto 42-92 | `rrhh` + `finanzas-contabilidad` |
| **Anual** | Impuesto sobre Circulación de Vehículos | SAT | Del 1 de enero al 31 de julio (o primer día hábil de agosto) | Ley del Impuesto sobre Circulación de Vehículos | `finanzas-contabilidad` (pago) + `legal-cumplimiento` (alerta) |
| **Anual** | Aguinaldo — primer pago (50%, período 1 dic – 30 nov) | Laboral | A más tardar 15 de diciembre | Decreto 76-78 | `rrhh` + `finanzas-contabilidad` |
| **Anual** | Actualización de RTU (personas jurídicas) | SAT (Agencia Virtual) | Al menos una vez al año, a más tardar en el mes de constitución | Código Tributario, Decreto 6-91 | `legal-cumplimiento` |
| **Anual** | Renovación / verificación de vigencia de Patente de Comercio y Licencia Municipal | Registro Mercantil / Municipalidad | Anual (confirmar trámite y calcomanía vigente según municipio) | Código de Comercio; Decreto 12-2002 | `legal-cumplimiento` |
| **Cada 5 años** | Renovación de Licencia Sanitaria de establecimiento y Registro Sanitario de productos alimenticios | MSPAS / DRCA | Antes de vencer los 5 años (iniciar trámite 3–4 meses antes) | Código de Salud, Decreto 90-97; RTCA 67.01.30 y 67.01.31 | `legal-cumplimiento` |
| **Eventual** | Impuesto de Timbres Fiscales (3% sobre contratos/documentos afectos) | SAT | Al otorgar el documento o contrato afecto | Decreto 37-92 Art. 5 | `finanzas-contabilidad` + `legal-cumplimiento` |

## Regla de alertas y perfil del contribuyente

1. En el onboarding, determinar el perfil del cliente usando `baseline/templates/guatemala/checklist-obligaciones-por-regimen.csv` (régimen IVA, régimen ISR, empleados, agente retención IVA, proveedores opcional simplificado, no residentes, rentas de capital, inmuebles, vehículos, ≥10 trabajadores, giro de alimentos/bebidas).
2. Activar únicamente las obligaciones que aplican al perfil del negocio (progresivo, sin ruido innecesario).
3. Avisar al dueño con al menos **7 días de anticipación** para impuestos y planillas, y **30 a 90 días** para licencias, permisos y registros sanitarios.
4. En caso de atraso, estimar el impacto con la fórmula de mora (0.0667% diario, Art. 92 Código Tributario), intereses resarcitorios (tasa anual publicada vigente; referencia 13% editable `[por confirmar tasa vigente del trimestre]`) y multa por presentación extemporánea (Q50/día, máximo Q1,000), aclarando que la SAT liquida el monto exacto al presentar.

## Fuentes

- Kit Contable Guatemala (Edición 2026, actualizado a diciembre de 2026): Plantillas 60, 61, 62 y Sistema Contable Guatemala (`Parametros`).
- Guías Word 01 a 10 (trámites mercantiles, SAT, IGSS/MINTRAB, MSPAS, municipalidad).
