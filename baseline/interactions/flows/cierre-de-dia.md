# Cierre de día: Caja/POS → Bancos/Finanzas → Inventario → Analítica

- **Versión:** v0.2.0
- **Estado de cada paso:** «Respaldado» sale de una fuente concreta; «Propuesta» no corre hoy ni está decidido.

Del corte de caja de la noche al lote de reportes. En un cliente de referencia corre hoy con hojas y {app_finanzas}; en la línea base, cada paso escribe en la tabla de su agente dueño.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    autonumber
    participant P as Personal de caja
    participant W as WhatsApp
    participant C as Caja/POS
    participant B as Bancos
    participant F as Finanzas y Contabilidad
    participant I as Inventario
    participant A as Analítica
    participant CEO as CEO
    participant D as Dueño
    P->>W: Foto/mensaje del corte en grupo Caja
    W->>C: Reenvío crudo (id, hora, remitente, media)
    C->>C: Registra cierre y cuadre vs umbral
    C-->>D: Diferencia sobre umbral (si hay)
    C->>A: Venta total del día
    C->>B: Lotes de tarjeta (lote, terminal, bruto)
    Note over B: Día siguiente: LIQ visible en banco
    B->>D: ¿OK para pasar LIQ a Caja?
    D-->>B: OK
    B->>C: Referencia, neto y retención por lote
    B->>B: Conciliación banco vs libro (noche)
    B-->>F: Conciliación y pendientes (propuesta)
    I->>I: Consumo noche N (regla de fecha)
    I->>A: Licor al costo (o «sumado al siguiente conteo»)
    CEO->>A: Pide lote (días del periodo)
    A->>CEO: Cifras por día con FALTA marcados
    CEO->>D: Lote
```

## Pasos

| # | De | A | Datos | Disparador | Salida | Estado | Fuente |
|---|---|---|---|---|---|---|---|
| 1 | Personal | WhatsApp | Foto o mensaje del corte | Fin del turno | Mensaje en el grupo de caja | Respaldado | REQ 4.k flujos actuales; CONV-WhatsApp |
| 2 | WhatsApp | Caja/POS | Reenvío crudo: id, hora GT, remitente, texto, ruta de la media | Mensaje nuevo en el grupo con regla de ruteo | Evidencia en Caja | Respaldado | routes/caja-nocturna.json; PERFIL-WhatsApp |
| 3 | Caja/POS | (propia) | Totales: venta, efectivo por moneda, tarjeta por lote, propina | Evidencia recibida | Cierre registrado y cuadre | Respaldado | RF-03 a RF-05; CONV-Caja |
| 4 | Caja/POS | Dueño | Diferencia contra el umbral y contra el sistema del POS | Diferencia sobre `caja.umbral_diferencia` | Aviso; `cash_difference` | Respaldado | RF-05; GUIA 3.2; CONV-Caja |
| 5 | Caja/POS | Analítica | Venta total del día | Cierre registrado | Venta disponible para el lote | Respaldado | REQ 4.k (Caja → Analítica); CONV-Caja |
| 6 | Caja/POS | Bancos | Lotes de tarjeta: número, terminal, bruto | Cierre registrado | Solicitud de LIQ | Respaldado | PERFIL-Bancos; CONV-Caja; CONV-Bancos |
| 7 | Bancos | Dueño | LIQ ubicadas, cruce por lote, retención | LIQ visibles en el banco (día siguiente) | Solicitud de OK (`post_card_settlement`) | Respaldado | REQ 2.1; CONV-Bancos; MEM |
| 8 | Bancos | Caja/POS | Referencia, neto y retención por lote | OK del dueño | Tarjeta asentada en tesorería | Respaldado | CONV-Bancos; CONV-Caja |
| 9 | Bancos | (propia) y Dueño | Movimientos nuevos, saldos por cuenta, pendientes | Rutina nocturna | Conciliación; pendientes por clasificar | Respaldado | RF-06; PERFIL-Bancos; CONV-Bancos |
| 10 | Bancos | Finanzas y Contabilidad | Conciliación y movimientos para el libro de caja | Conciliación terminada | Libro de caja al día | **Propuesta** | Anexo A (fin.transactions de Finanzas); no corre hoy en un cliente de referencia |
| 11 | Inventario | Analítica | Consumo al costo de la noche (familia licor) | Rutina diaria tras la carga de ajustes/conteo | Consumo disponible para el lote | Respaldado | REQ 4.k (Inventario → Analítica); CONV-Inventario |
| 12 | Inventario | Grupo Inventario / Alertas | Aviso de conteo no hecho | Filtro vacío o conteo faltante | Aviso al grupo | **Propuesta** | OFERTA (resultado 2, grupos) |
| 13 | CEO | Analítica | Periodo del lote | Día y hora del lote | Solicitud | Respaldado | CONV-Analitica |
| 14 | Analítica | CEO → Dueño | Venta total y licor al costo por día, FALTA marcados | Solicitud del CEO | Lote al dueño | Respaldado | REQ 2.1, 4.k; CONV-Analitica |

## Escalación

- Diferencia de caja sobre el umbral → dueño (RF-05).
- Falta el cierre del día → Caja avisa (PERFIL-Caja).
- WhatsApp desvinculado → `needs_human`, operador y dueño (RF-14).
- Sesión del banco o del sistema de inventario caducada → el dueño inicia sesión (REQ 2.2 punto 1).
- Cambio de flujo o permisos → CEO (perfiles de todos los bots).

## Pendientes

- PENDIENTE: Quién escribe en `fin.transactions` el efectivo y la tarjeta (Finanzas según Anexo A; Caja y Bancos en un cliente de referencia).
- PENDIENTE: Paso 10 (Bancos → Finanzas) es propuesta.
- PENDIENTE: Paso 12 (aviso al grupo) es propuesta de la oferta.
