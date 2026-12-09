# Reportería: todos → Analítica → grupo de WhatsApp

- **Versión:** v0.2.0
- **Estado de cada paso:** «Respaldado» sale de una fuente concreta; «Propuesta» no corre hoy ni está decidido.

Analítica no opera: consolida lo que registran los demás agentes. Hoy en un cliente de referencia el lote lo pide el CEO y va al chat del dueño; el envío directo a un grupo de reportes es la estructura recomendada de la oferta.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    autonumber
    participant C as Caja/POS
    participant I as Inventario
    participant B as Bancos
    participant FA as Facturación
    participant F as Finanzas y Contabilidad
    participant A as Analítica
    participant CEO as CEO
    participant W as WhatsApp
    participant G as Grupo Reportes / Gerencia
    participant D as Dueño
    C->>A: Venta total por día
    I->>A: Licor al costo por día
    B-->>A: Lectura de bank (vistas)
    FA-->>A: Lectura de fel (vistas)
    F-->>A: Lectura de fin/acct (vistas)
    CEO->>A: Pide lote (días)
    A->>CEO: Cifras por día con FALTA
    CEO->>D: Lote (hoy, chat del dueño)
    A->>W: Reporte del día (propuesta)
    W->>G: Publicación en el grupo (propuesta)
    D->>A: Consulta libre por WhatsApp
    A->>D: Respuesta con datos del negocio
```

## Pasos

| # | De | A | Datos | Disparador | Salida | Estado | Fuente |
|---|---|---|---|---|---|---|---|
| 1 | Caja/POS | Analítica | Venta total por día | Cierre registrado | Dato disponible | Respaldado | REQ 4.k; CONV-Caja |
| 2 | Inventario | Analítica | Licor al costo por día | Consumo calculado | Dato disponible | Respaldado | REQ 4.k; CONV-Inventario |
| 3 | Bancos, Facturación, Finanzas | Analítica | Lectura de `bank`, `fel`, `fin`, `acct` por vistas | Siempre (solo lectura) | Vistas de `analytics` | Respaldado | Anexo A (Analítica lector) |
| 4 | CEO | Analítica | Periodo del lote | Día y hora del lote | Solicitud | Respaldado | CONV-Analitica |
| 5 | Analítica | CEO → Dueño | Cifras por día con faltantes | Solicitud | Lote | Respaldado | REQ 2.1; CONV-Analitica |
| 6 | Analítica | WhatsApp → Grupo Reportes / Gerencia | Venta del día, costo de insumos, % de uso del licor | Diario (hora por definir) | Mensaje en el grupo | **Propuesta** | OFERTA (resultado 3 y grupos) |
| 7 | Dueño | Analítica | Pregunta en lenguaje normal | Consulta | Respuesta | **Propuesta** | OFERTA («Cuando usted lo necesite»); RF-20 |

## Escalación

- Dato faltante → se publica como FALTA con su motivo; nunca se rellena (RNF-09).
- Envíos a grupos externos → aprobación si aplica (RNF-10).

## Pendientes

- PENDIENTE: Si el reporte diario al grupo entra en la línea base (hoy el cliente de referencia tiene lotes dos veces por semana).
- PENDIENTE: Quién dispara el lote (CEO en las conversaciones; Analítica según la memoria).
- PENDIENTE: Fórmulas de costo de insumos y % de licor.
