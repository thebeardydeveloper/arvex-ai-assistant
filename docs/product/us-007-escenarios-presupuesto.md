# US-007 — Escenarios de presupuesto mensual de IA, canal e infraestructura

- **Estado:** Borrador (insumo para una decisión del propietario; no fija presupuesto)
- **Fecha:** 2026-12-10
- **Autor:** coordinador
- **Issue:** #10 (US-007) · bloquea #13 (US-011, ADR-0002 modelos de IA) · insumo de #7 (US-004, precio objetivo)
- **Moneda:** USD. Precios de lista vigentes al 2026-12-10 según las fuentes de §7.

> Convención: **[Hecho]** verificado; **[Supuesto]** a validar con datos reales; **[Propuesta]**; **[Pregunta]**.

---

## 1. Conclusión primero

1. **WhatsApp probablemente cueste más que la IA.** Desde el 1 de octubre de 2026 Meta cobra los mensajes de servicio que superan 1.000 por número y por mes **[Hecho]**, y lo que circula públicamente para Argentina ronda USD 0,03 por mensaje **[Supuesto: tarifa de terceros, falta confirmarla en la tarifa oficial en ARS]**. Con volumen de pizzería, eso son cientos de dólares por mes antes de gastar un token.
2. **La elección de modelo mueve el costo de IA unas 20 veces** entre un modelo chico y uno grande. Por eso el ADR-0002 tiene que elegir con un set de evaluación: el modelo más barato que pase el set, no el mejor en abstracto.
3. **Para el piloto (M4), con dos negocios, el rango realista va de unos USD 250 a 1.800 por mes**, según el volumen y el modelo. El valor central, con modelo intermedio y volumen medio, ronda **USD 900 por mes**.
4. **Durante M1–M2 (desarrollo, sin tráfico real) el gasto es bajo:** entre USD 50 y 500 por mes, sobre todo infraestructura y corridas de evaluación.
5. El dato que más cambia todo es el **volumen real de conversaciones** de la pizzería y la estética (§6).

## 2. Supuestos del modelo de costo

### 2.1 Volumen **[Supuesto]**

| Negocio | Bajo | Medio | Alto |
| :- | -: | -: | -: |
| Estética (conversaciones/mes) | 300 | 450 | 600 |
| Pizzería (conversaciones/mes) | 800 | 1.600 | 2.500 |
| **Total piloto** | **1.100** | **2.050** | **3.100** |

Una conversación es un intercambio completo con un cliente (consulta, reserva o pedido).

### 2.2 Forma de una conversación **[Supuesto]**

- 6 mensajes salientes del negocio por conversación.
- 12 llamadas al modelo por conversación (turnos más ciclos de herramientas).
- Por llamada: unos 9.000 tokens de entrada (instrucciones, herramientas e historial), de los cuales unos 7.000 salen de caché, y unos 500 tokens de salida, razonamiento incluido.
- Por conversación: unos 108.000 tokens de entrada (84.000 de caché) y unos 6.000 de salida.

### 2.3 Precios de modelos de referencia **[Hecho, precios de lista de Anthropic al 2026-11-03]**

Se usan como referencia de tres "tamaños" de modelo. **No implica elegir proveedor:** el ADR-0002 compara Anthropic, OpenAI, Google y modelos abiertos con el mismo set de evaluación.

| Tamaño | Modelo de referencia | Entrada / 1M | Salida / 1M | Lectura de caché / 1M | Costo estimado por conversación |
| :- | :- | -: | -: | -: | -: |
| Chico | Claude Haiku 5.5 | 0,10 | 0,50 | ~0,01 **[Supuesto]** | ~0,01 |
| Intermedio | Claude Sonnet 5.5 | 2,00 | 10,00 | 0,10 | ~0,12 |
| Grande | Claude Opus 5.5 | 4,00 | 20,00 | 0,20 | ~0,23 |

Rango razonable por conversación: chico 0,005–0,02; intermedio 0,08–0,20; grande 0,15–0,40.

### 2.4 WhatsApp **[Hecho para las reglas; Supuesto para la tarifa]**

- Cobro por mensaje entregado, según categoría y país del destinatario. Los mensajes de los clientes al negocio no se cobran.
- Mensajes de servicio (respuestas dentro de las 24 h): 1.000 gratis por número y por mes; el excedente se cobra. Varios proveedores indican que se cobra a la tarifa de utility del país, sin descuento por volumen.
- Plantillas de utility (confirmaciones, recordatorios) y marketing: se cobran siempre.
- Tarifas de referencia para Argentina (terceros, a confirmar): utility ~USD 0,030 (~ARS 37,7), marketing ~USD 0,071 (~ARS 89,6).
- Con coexistencia, lo que el personal envía desde la app del celular **no se cobra**.

### 2.5 Infraestructura **[Supuesto, se valida en el ADR-0004]**

PaaS administrado con producción y staging: aplicación, PostgreSQL administrado, cola, observabilidad, backups y dominio. Rango: **USD 60–250 por mes** (central: 150).

### 2.6 Evaluación y desarrollo **[Supuesto]**

Corridas del set de evaluación de IA en CI y pruebas manuales: el equivalente a unas 1.500 conversaciones por mes. Chico ~15, intermedio ~180, grande ~350 USD por mes.

**Fuera de este presupuesto:** la suscripción o el consumo de Claude Code que usan los agentes para desarrollar, dominio y email corporativo ya existentes, asesoría legal y contable, y el costo de tu tiempo.

## 3. Costo de WhatsApp en el piloto

| Componente | Bajo | Medio | Alto |
| :- | -: | -: | -: |
| Estética: servicio excedente | 24 | 51 | 78 |
| Estética: recordatorios (utility) | 8 | 12 | 15 |
| Pizzería: servicio excedente | 114 | 258 | 420 |
| **Total WhatsApp / mes** | **~150** | **~320** | **~515** |

## 4. Escenarios del piloto (M4), USD por mes

| Componente | Chico · bajo | Chico · medio | Intermedio · medio | Grande · medio | Grande · alto |
| :- | -: | -: | -: | -: | -: |
| IA en producción | 11 | 21 | 246 | 472 | 713 |
| Evaluación y desarrollo | 15 | 15 | 180 | 350 | 350 |
| WhatsApp | 150 | 320 | 320 | 320 | 515 |
| Infraestructura | 60 | 150 | 150 | 150 | 250 |
| **Total** | **~240** | **~510** | **~900** | **~1.290** | **~1.830** |

Un esquema mixto (modelo chico para consultas simples, intermedio para reservas y casos ambiguos) caería, con volumen medio, cerca de **USD 600–700**. Solo conviene si el set de evaluación muestra que el modelo chico alcanza en esos casos.

## 5. Lectura por negocio (insumo para el precio objetivo, US-004)

Volumen medio, sin infraestructura compartida:

| Negocio | IA chico | IA intermedio | IA grande | WhatsApp | Total con intermedio |
| :- | -: | -: | -: | -: | -: |
| Estética (450 conv.) | 5 | 54 | 104 | 63 | ~117 |
| Pizzería (1.600 conv.) | 16 | 192 | 368 | 258 | ~450 |

**Implicancias [Propuesta]:**

- Con modelo intermedio, una pizzería con mucho movimiento puede costar más de lo que una PyME argentina pagaría por el producto. Hay que diseñar el precio para que **el consumo de WhatsApp se traslade al cliente**, como hacen la mayoría de las plataformas, y elegir el modelo con evaluación.
- **Mandar menos mensajes ahorra plata real:** una respuesta en un solo mensaje en vez de tres burbujas, menos confirmaciones redundantes y aprovechar la ventana de 24 h. Esto pasa a ser un requisito de diseño del asistente, no un detalle.
- Medir el costo por conversación desde el día uno (US-046, US-153) es imprescindible para validar H5.

## 6. Decisión que necesito de vos

**[Pregunta] 1 — Techo mensual.** Tres opciones:

| Opción | Durante M1–M2 | Durante el piloto (M4) | Qué permite |
| :- | -: | -: | :- |
| Ajustada | USD 150 | USD 500 | Solo modelos chicos; volumen bajo a medio |
| **Intermedia (recomendada)** | **USD 300** | **USD 1.000** | Modelo intermedio a volumen medio, o mixto con margen |
| Holgada | USD 500 | USD 1.800 | Modelo grande o volumen alto sin preocuparse |

Recomiendo la intermedia: da margen para que la evaluación elija sin que el presupuesto decida la calidad, y los límites duros por organización (US-044) cortan cualquier desvío. En todos los casos propongo alertas al 50 %, 80 % y 100 % del techo, y suspensión automática del asistente de una organización si supera su límite, con aviso al propietario.

**[Pregunta] 2 — Volumen real.** ¿Cuántas conversaciones por WhatsApp tienen por mes, más o menos, la pizzería y la estética? Y si podés: cuántos pedidos por día tiene la pizzería y cuántos turnos por semana la estética.

**[Pregunta] 3 — Tarifa oficial.** Cuando tengas acceso a WhatsApp Manager (paso 4 de la guía de US-006), bajá la tarifa en ARS para Argentina y confirmamos el valor de los mensajes de servicio y de utility.

## 7. Fuentes (consultadas el 2026-12-10)

- Meta, [Pricing on the WhatsApp Business Platform](https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing): modelo por mensaje, 1.000 mensajes de servicio gratis por número desde el 2026-10-01, utility dentro de la ventana con cargo desde esa fecha, facturación en ARS desde 2026-04-01.
- Meta, [Onboarding WhatsApp Business app users](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users): los mensajes enviados desde la app siguen gratis con coexistencia.
- SleekFlow, [Precios por mensaje](https://help.sleekflow.io/es_/whatsapp/pricing): tarifas de referencia para Argentina en USD (terceros).
- Invent, [WhatsApp pricing Argentina](https://www.useinvent.com/whatsapp-pricing/argentina): tarifas de referencia en ARS (terceros).
- Wati, [WhatsApp service message pricing](https://www.wati.io/en/blog/whatsapp-service-message-pricing/): servicio excedente a la tarifa de utility, sin descuento por volumen (terceros).
- Anthropic, lista de precios de modelos vigente al 2026-11-03 (documentación de la API).
