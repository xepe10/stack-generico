# Trámites de formalización, permisos y cumplimiento — Guatemala

- **Agente dueño:** Legal y Cumplimiento (`legal-cumplimiento`)
- **Versión:** v0.3.0
- **Alcance:** línea base (genérico, Guatemala)
- **Skills que usa:** `legal-tramites-guatemala`, `legal-registro-documentos`, `legal-alertas-vencimiento`
- **Referencia:** `baseline/processes/calendario-fiscal-gt.md`

## Disparador

- Apertura o formalización de un negocio nuevo, cambio de local o giro, lanzamiento de alimentos/bebidas empacados, renovación anual/quinquenal o cierre formal de empresa.

## Entradas

- Datos del negocio, propietarios/socios, DPI, NIT, patente, dirección del establecimiento y contratos.

## Catálogo de trámites y requisitos (Guías 01–10 Guatemala 2026)

1. **Formalización mercantil:**
   - *Comerciante Individual y Patente de Comercio (Guía 01):* inscripción en Registro Mercantil (costo aprox. Q200, 1 a 3 semanas; dueño responde con patrimonio personal). `[por confirmar detalle de pasos y aranceles vigentes; Guía 01 fuente solo incluye resumen]`.
   - *Sociedad Anónima (S.A.) o S.R.L. (Guía 02, Decreto 2-70 Arts. 14–87):* escritura pública ante notario, inscripción en Registro Mercantil, activación de NIT en SAT dentro de 30 días (Decreto 6-91 Arts. 120–125); toma 3 a 6 semanas; reserva legal 5% de utilidad neta (Art. 36).
   - *Ventanilla Ágil de Empresas (Guía 03):* coordina en un solo proceso Registro Mercantil (patente), SAT (NIT), IGSS (número patronal) y Municipalidad (licencia).
2. **SAT: NIT, RTU y FEL (Guía 08):**
   - Inscripción en RTU, obtención de NIT y habilitación en Factura Electrónica en Línea (FEL) son gratuitos.
   - Personas jurídicas deben **actualizar su RTU al menos una vez al año**, a más tardar en el mes de su constitución (si no lo hacen, la SAT bloquea gestiones).
   - Habilitar libros de compras y ventas y libros contables ante la SAT.
3. **Permisos sanitarios MSPAS / DRCA (clave en bares, restaurantes y alimentos):**
   - *Licencia Sanitaria del Establecimiento (Guía 05, Código de Salud Decreto 90-97, RTCA 67.01.30):* obligatoria para fabricar, procesar, almacenar o vender alimentos/bebidas. Requiere patente, NIT, DPI, croquis del local, inspección sanitaria y pago de arancel. **Vigencia: 5 años.**
   - *Registro Sanitario de Productos Alimenticios (Guía 06, RTCA 67.01.31 y 67.01.32):* obligatorio para todo alimento o bebida empacado. Requiere licencia sanitaria vigente, ficha técnica, análisis de laboratorio y etiqueta conforme a norma. Toma 1 a 3 meses; **vigencia: 5 años.**
4. **Licencia municipal y otros permisos locales (Guía 10):**
   - Licencia / patente municipal de funcionamiento (Código Municipal Decreto 12-2002).
   - Visto bueno de Bomberos (locales con atención al público o riesgo).
   - Licencia ambiental ante el MARN (Decreto 68-86, si la actividad tiene impacto ambiental).
   - Permisos de importación/exportación (si aplica).
5. **Renovaciones periódicas (Guía 07):**
   - Verificar anualmente la renovación/vigencia de Patente de Comercio, Licencia Municipal y RTU (personas jurídicas).
   - Monitorear vencimientos de Licencias/Registros Sanitarios (iniciar trámite 3–4 meses antes de los 5 años) y pago anual de Circulación de Vehículos (antes del 31 de julio).
6. **Cierre o liquidación formal de empresa (Guía 09):**
   - Nunca dejar de operar sin cancelar formalmente (las obligaciones tributarias siguen acumulando multas).
   - En sociedad: acuerdo de disolución en asamblea → escritura ante notario → inscripción de liquidador → balance final → cancelación de patentes en Registro Mercantil → cese ante SAT → finiquitos laborales y baja patronal en IGSS. Conservar libros y documentos por el plazo legal.

## Salidas

- Checklist paso a paso en lenguaje claro para el dueño
- Documentos archivados en bucket privado (`legal.documents`) con alertas programadas (`legal.document_renewals`)

## Tablas

- `legal.documents` (propuesta, pendiente de migración)
- `legal.document_renewals` (propuesta, pendiente de migración)

## A quién entrega

- Dueño: guías claras, listas de requisitos y alertas de vencimiento
- Finanzas y Contabilidad: aranceles o impuestos asociados a trámites (timbres 3%, circulación, patentes)
- CEO: trámites societarios (escrituras, nombramientos, disolución)

## Fuentes

- Kit Contable Guatemala 2026: Guías Word 01 a 10 y Plantilla 65 (Costos de constitución).
- Código de Comercio (Decreto 2-70), Código Tributario (Decreto 6-91), Código de Salud (Decreto 90-97), Código Municipal (Decreto 12-2002), Decreto 68-86 (MARN).
