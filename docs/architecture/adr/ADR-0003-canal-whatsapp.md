# ADR-0003 — Canal WhatsApp: modelo de integración con WhatsApp Business Platform

- **Estado:** Aceptado
- **Fecha:** 2026-12-10
- **Autor:** software-architect
- **Aprobación:** propietario, 2026-12-13, DEC-0009 (aprobado tal como está, con las recomendaciones del ADR en sus preguntas abiertas y las condiciones de seguridad vigentes)
- **Requisitos relacionados:** US-012 (hito M0). Implementan: US-050 (canal WhatsApp), US-052 (plantillas), US-063, US-153 (medición de consumo). Afecta a US-004 (precio) y US-005 (pilotos externos). No hay `REQ-*` aprobados todavía.
- **Decisiones vigentes aplicadas:** DEC-0003 (canal inicial WhatsApp), DEC-0005 (número configurable por negocio vía Embedded Signup, coexistencia o número nuevo), DEC-0006 (la plataforma paga WhatsApp a Meta y lo cobra dentro de la suscripción), DEC-0007 (sin importar historial ni contactos en coexistencia), DEC-0008 (sin BSP con cargo fijo por número como respaldo por defecto).
- **Dependencias con otros ADR:** ADR-0001 (propuesto: Fastify `api` + `worker`, pg-boss, RLS, ruteo de canal en `platform.channel_routes`), ADR-0004 (hosting y secretos), ADR-0005 (autenticación del panel: el alta de canal la inicia un usuario autenticado), ADR-0002 (modelos de IA; solo por el costo total por conversación).
- **Historial de cambios:**
  - 2026-12-10 — Versión inicial.
  - 2026-12-10 — Se alinea el ruteo de webhooks con ADR-0001 corregido por SEC-002/C3: `platform.channel_routes`, `resolve_channel_route` y resolución por `entry`.
  - 2026-12-10 — **Revisión por DEC-0006, DEC-0007 y DEC-0008.** (1) Se reemplaza la propuesta "cada negocio paga sus mensajes a Meta" por una transición en tres etapas: el propietario paga sus propias cuentas en el piloto; antes de sumar clientes externos (US-005), la plataforma usa la línea de crédito de un Solution Partner con cobro solo por mensaje mediante una Multi-Partner Solution; ser Solution Partner propio queda como evaluación futura. (2) Se elimina el respaldo con 360dialog (cargo fijo por número) y se reemplaza por un BSP con cobro por mensaje. (3) Historial y contactos no se importan: se define cómo se evita la sincronización. (4) Se agregan `billing_mode` por conexión y límites de gasto por organización aplicados fuera del modelo, porque la plataforma pasa a pagar lo que envía cada negocio. La integración técnica (Tech Provider directo con Cloud API) no cambia. Sigue en estado Propuesto.

> Convención: **[Hecho]** verificado en documento aprobado o fuente citada (consultada el 2026-12-10) · **[Supuesto]** asumido para avanzar · **[Propuesta]** requiere aprobación · **[Pregunta]** decide el propietario.

---

## Contexto

### Qué decide este ADR

1. Cómo se conecta la plataforma con WhatsApp Business Platform para que **cada organización conecte su propio número** (DEC-0005): rol frente a Meta, credenciales por organización, webhooks y coexistencia.
2. **Cómo paga la plataforma los mensajes** de negocios cuya cuenta de WhatsApp (WABA) es del cliente (DEC-0006), y la transición desde el piloto hasta los clientes externos.

No decide: el precio de la suscripción ni cuántos mensajes incluye (US-004, `product-owner`), diseño funcional de la bandeja y del traspaso humano/asistente (EP-07, `business-analyst`), catálogo de plantillas (US-052), análisis legal de datos personales (US-021) ni el tratamiento impositivo de re-facturar mensajes (asesoría contable).

### Hechos que restringen la decisión

**Decisiones del propietario**

- **[Hecho, DEC-0005]** Cada negocio conecta su número desde su cuenta con Embedded Signup, sea con coexistencia o con número nuevo. El desarrollo de M1 usa el número de prueba de Meta.
- **[Hecho, DEC-0006]** El costo de WhatsApp es transparente para el negocio: lo paga la plataforma a Meta y se cobra dentro de la suscripción. Hace falta una línea de crédito de Meta (propia o de un Solution Partner) antes de sumar clientes externos. Durante el piloto, los negocios son del propietario.
- **[Hecho, DEC-0007]** En coexistencia no se importan el historial de 180 días ni los contactos.
- **[Hecho, DEC-0008]** Se descarta un BSP con cargo fijo por número (p. ej. 360dialog) como respaldo por defecto.

**Integración (sin cambios respecto de la versión anterior)**

- **[Hecho, Meta]** Embedded Signup devuelve `waba_id`, `phone_number_id` y un código que el servidor intercambia (`GET /oauth/access_token`) por un **business token** acotado a ese cliente. Después se suscribe la app a los webhooks del cliente (`POST /<WABA_ID>/subscribed_apps`) y se registra el número (`POST /<PHONE_NUMBER_ID>/register` con PIN de 6 dígitos). Todo server-to-server.
- **[Hecho, Meta]** Para ser Tech Provider: negocio verificado y App Review aprobada con acceso avanzado a `whatsapp_business_messaging` y `whatsapp_business_management`.
- **[Hecho, Meta]** Límite de alta: 10 cuentas nuevas por ventana móvil de 7 días; con Business Verification, App Review y Access Verification sube a 200.
- **[Hecho, Meta]** Los webhooks se firman con HMAC-SHA256 del cuerpo con el app secret, en `X-Hub-Signature-256`. Se verifica sobre el cuerpo crudo y en tiempo constante.

**Quién puede pagar los mensajes de un cliente**

- **[Hecho, Meta, Partners overview]** Solo los **Solution Partners** tienen línea de crédito y pueden extenderla a sus clientes, que así no cargan un medio de pago. Los clientes de un **Tech Provider** "must provide their own payment method" y Meta les factura el uso. Los **Tech Partners** tampoco tienen línea de crédito. Meta describe hacerse Solution Partner como "a lengthy process" y sugiere ser Tech Provider si no se necesita línea de crédito.
- **[Hecho, Meta y WhatsApp Business]** La postulación a Solution Partner se hace por el programa Meta Business Partners. **Ninguna de las páginas consultadas publica requisitos de elegibilidad** (antigüedad, volumen, facturación, evaluación crediticia) ni plazos.
- **[Hecho, Meta, Managing credit lines]** El Solution Partner es el "Bill To Party" de todos los negocios que comparten su línea: "You are liable for and will pay Meta for all WhatsApp Business Platform spend made by these businesses". Si se deja de compartir la línea con una WABA, "all messaging for that Messaging account is blocked". Meta indica que está probando un procedimiento nuevo para compartir la línea.
- **[Hecho, Meta] Moneda, con una discrepancia:** la página de líneas de crédito lista como monedas del cliente AUD, EUR, GBP, IDR, INR y USD. La guía de alta como Solution Partner lista ARS y USD, entre otras, y aclara que "your credit line must also support the currency". La moneda de una WABA se fija al crearla (hay APIs de migración de moneda). Hay que confirmar con el partner si su línea admite ARS.
- **[Hecho, Meta, Multi-Partner Solutions]** Un Tech Provider y un Solution Partner gestionan en conjunto los activos del cliente. Los clientes dados de alta con el `solution_id` **comparten la línea de crédito del Solution Partner**. Quien crea la solución define qué app puede enviar mensajes ("Only me" u "Only my partner"). Si la app del Tech Provider llama a las APIs de Meta, igual necesita App Review. Hasta 200 clientes nuevos por semana por solución. Una solución aceptada no se puede rechazar. Para desactivarla, el partner tiene que aceptar la baja. Las condiciones económicas entre los partners no las define Meta.
- **[Hecho, Meta, Tech Partner]** Requisitos para pasar de Tech Provider a Tech Partner: promedio de 2.500 mensajes diarios en 7 días entre todos los clientes, 10 cuentas activas, calidad de WhatsApp y Messenger dentro de límites, y la capacitación Meta Blueprint. No da línea de crédito.

**Solution Partners con cobro por mensaje (precios de lista)**

- **[Hecho, Gupshup]** Página de precios self-serve para ISV: "Gupshup charges a standard 0.001 USD per message fee", y los cargos de WhatsApp se facturan al costo ("billed at actuals"). La página no indica fecha de vigencia ni cargo por número. La documentación de partners dice que a los clientes dados de alta con Embedded Signup desde su portal "the Gupshup credit line will be automatically assigned" y que un Tech Provider necesita un Solution ID conjunto con Gupshup. **No documenta** si el Tech Provider puede enviar directo por Cloud API con su app ni si soporta coexistencia.
- **[Hecho, Infobip]** Precios por mensaje para Argentina, "Last updated December 10, 2026": utility, authentication y free form USD 0,035384; marketing (Cloud) USD 0,0858; marketing (ex MM Lite) USD 0,078. No lista cargo mensual ni por número. Es un precio total: no se puede separar el recargo sin la tarifa oficial de Meta en la misma moneda. Tiene un programa de Tech Provider con Infobip como Solution Partner. La página no explica quién paga a Meta ni si se envía por Cloud API o por la API de Infobip. Tiene documentación de coexistencia.
- **[Hecho, Twilio]** USD 0,005 por mensaje entrante o saliente, más la tarifa de Meta trasladada sin recargo declarado ("Pricing current as of September 2026"). Según su FAQ del programa de Tech Provider, Meta le factura a Twilio y Twilio le factura al ISV las tarifas de Meta y las propias. La integración se hace por la API de Twilio ("won't need to call any Meta APIs"). **Coexistencia no documentada.**
- **[Hecho, 360dialog]** Plan de partner desde USD 300/mes con 5 números. Su programa de Tech Provider menciona líneas de crédito. Descartado por DEC-0008.
- **Presencia en Latinoamérica:** no se verificó presencia comercial local, facturación en Argentina ni pago en ARS de ninguno. Infobip publica precios para Argentina.

**Coexistencia y sincronización**

- **[Hecho, Meta]** Coexistencia: requiere ser Tech Provider o Solution Partner; throughput fijo de 20 mps por número. Lo que se envía desde la app sigue siendo gratis y lo que se envía por Cloud API se cobra a la WABA.
- **[Hecho, Meta]** Contactos e historial se sincronizan con `POST /<PHONE_NUMBER_ID>/smb_app_data` (`sync_type`: `smb_app_state_sync` o `history`). Hay **24 h** desde el alta: "otherwise they must be offboarded and they must complete the flow again". El negocio elige en la app si comparte el historial; si no lo comparte, llega un webhook `history` con error 2593109. Los cambios posteriores de contactos generan webhooks `smb_app_state_sync`. Las suscripciones a esos campos son **por app**, no por cliente.

**Costo**

- **[Hecho, US-007]** Con volumen medio del piloto (2.050 conversaciones por mes, 2 números), WhatsApp cuesta unos USD 150–515 por mes solo en tarifas de Meta (central ~320), con tarifas de referencia de terceros (utility ~USD 0,030, marketing ~USD 0,071). Es el componente de costo más grande junto con la IA.
- **[Hecho, Meta]** Precio por mensaje entregado, por categoría y país. 1.000 mensajes de servicio gratis por número y por mes; desde el 2026-10-01 se cobra el excedente. ARS disponible como moneda de facturación desde 2026-04-01.

### Supuestos

- **[Supuesto]** La verificación del negocio y la App Review demoran de días a algunas semanas. Impacto si es peor: corre el inicio del piloto (M4), no M1.
- **[Supuesto]** Ningún piloto supera 20 mps por número.
- **[Supuesto]** Con una línea de crédito compartida, la tarifa de Meta por mensaje es la misma que paga el negocio directo; lo que cambia es el recargo del partner. Impacto si es falso: cambia la comparación de costos.
- **[Supuesto]** Un Solution Partner va a pedir pago anticipado (billetera prepaga) o garantía a una empresa nueva, en USD. Impacto: capital de trabajo y medio de pago en dólares desde Argentina (impuestos y percepciones a confirmar con el contador).
- **[Supuesto]** El recargo de Gupshup se aplica a mensajes entrantes y salientes. Impacto si solo aplica a salientes: el costo baja a la mitad.
- **[Supuesto]** Para una empresa nueva sin volumen, la postulación a Solution Partner propio no es viable en los próximos meses. Se infiere de "lengthy process", de que Meta no publica criterios y de que el programa lo integran proveedores con clientes y volumen. No se verificó con Meta.

---

## Alternativas consideradas

### 1. Integración técnica

Se mantiene la conclusión de la versión anterior. **Tech Provider directo con Cloud API** (app propia, Embedded Signup propio, business token por organización) es la única opción que da coexistencia nativa, un solo adaptador contra Meta y control total de webhooks y errores. Un BSP intermediario como integración principal suma un recargo y una dependencia, y no reduce el riesgo de Meta. **Novedad:** la Multi-Partner Solution permite conservar esta integración y sumar la línea de crédito de un Solution Partner, siempre que el partner acepte que nuestra app envíe los mensajes.

### 2. Vía de pago de los mensajes (DEC-0006)

Volumen de referencia: escenario medio de US-007, unos 12.300 mensajes salientes y unos 12.300 entrantes por mes (2 números). Tarifa de Meta igual en todas las vías: **~USD 150–515 por mes** (central ~320). La columna de costo muestra **solo lo que se suma a la tarifa de Meta**.

| Vía | Ventajas | Desventajas | Recargo sobre Meta (USD/mes, piloto) | Riesgos | Reversibilidad |
| :- | :- | :- | :- | :- | :- |
| **P1. Meta directo: cada negocio paga a Meta con su medio de pago** | Sin intermediario ni recargo; la plataforma no financia mensajes | **Incompatible con DEC-0006 para clientes externos.** Válida solo para negocios del propietario, que paga sus propias cuentas | 0 | Ninguno nuevo | Alta |
| **P2. Solution Partner propio con línea de crédito** | Sin recargo; control total; habilita crear WABAs para el cliente | Proceso largo con requisitos no publicados; la plataforma es responsable de todo lo que gastan sus clientes; soporte de primer nivel a cargo propio; poco viable para una empresa nueva | 0 de recargo; costo fijo en esfuerzo, garantías y operación de cobranza (no estimable sin los requisitos de Meta) | Rechazo o demora indefinida; riesgo crediticio | Media |
| **P3. Tech Provider + Multi-Partner Solution con un Solution Partner de cobro por mensaje** (Gupshup, Infobip) | Cumple DEC-0006 sin ser Solution Partner; se mantiene nuestra app, el Embedded Signup y la Cloud API (si el partner acepta "Only me" o ambas); sin cargo por número | Contrato y contraparte nueva; el partner accede a los activos del cliente; la baja de la solución requiere que el partner acepte; condiciones comerciales no publicadas para este esquema | **Gupshup:** USD 0,001 por mensaje ≈ **12–25** (saliente o ambos sentidos). **Infobip:** precio total publicado; recargo no separable. Si su tarifa de utility (USD 0,0354) se compara con la referencia de terceros de US-007 (USD 0,030), queda ~18 % arriba ≈ **25–95** **[inferencia de baja confianza]** | Que el partner exija enviar por su API; prepago en USD; moneda de la línea (ARS) | Media: salir requiere la aceptación del partner y mover la línea de crédito |
| **P4. BSP intermediario por mensaje usando su API** (Twilio; o Gupshup o Infobip por su API) | El BSP factura todo; puede evitar nuestra App Review | Doble dependencia; adaptador contra la API del BSP; **Twilio cobra también los entrantes y no documenta coexistencia** (choca con DEC-0005) | **Twilio:** USD 0,005 × ~24.600 ≈ **123** (~38 % de la tarifa central de Meta) | Igual que P3, más la migración de números si se cambia de BSP | Media-baja |
| **P5. BSP con cargo fijo por número** (360dialog) | Coexistencia documentada | **Descartada por DEC-0008** (rentabilidad) | ~300 fijos | — | — |
| **P6. Tarjeta de la plataforma cargada en la WABA de cada cliente** | Simple en apariencia | No es una vía oficial de Meta para terceros; los datos de la tarjeta quedan en la cuenta del cliente, que puede quitarla; sin control ni conciliación; no escala | 0 | Cumplimiento con Meta y pérdida de control financiero | — |
| **P7. Posponer** | — | Bloquea US-005 y el precio (US-004) | Costo de oportunidad | — | — |

### Comparación de candidatos para P3 (Solution Partner de cobro por mensaje)

| Criterio | Gupshup | Infobip | Twilio (solo como P4) |
| :- | :- | :- | :- |
| Cargo fijo por número | No publicado (no figura) | No publicado (no figura) | No |
| Recargo publicado | USD 0,001 por mensaje | Precio total por mensaje (Argentina publicada) | USD 0,005 por mensaje, entrante o saliente |
| Línea de crédito para clientes de un Tech Provider | **Sí, documentada** (Solution ID conjunto) | Programa de Tech Provider documentado; línea de crédito **no documentada** | Meta le factura a Twilio y Twilio al ISV |
| Envío por Cloud API con nuestra app | No documentado | No documentado | No: API de Twilio |
| Coexistencia | No verificada | Documentada | No documentada |
| Fecha de la fuente de precios | Sin fecha | 2026-12-10 | Septiembre de 2026 |

---

## Decisión propuesta

**[Propuesta]**

1. **Integración:** la plataforma es **Tech Provider directo de Meta con Cloud API**. Cada organización conecta su número con el Embedded Signup de la plataforma, en coexistencia o con número nuevo. Sin cambios respecto de la versión anterior.
2. **Pago de mensajes:** transición en tres etapas.
3. **Respaldo si la App Review se rechaza o se demora:** conectar los pilotos de forma temporal por la API del mismo Solution Partner elegido para P3 (cobro por mensaje). Se descarta 360dialog (DEC-0008). Twilio queda como última opción porque no documenta coexistencia.

### Transición de la vía de pago

```mermaid
flowchart LR
  E1["Etapa 1 — Piloto (M1–M4)<br/>P1: el propietario paga<br/>sus WABAs a Meta"] --> E2["Etapa 2 — Antes de US-005<br/>P3: Multi-Partner Solution<br/>con Solution Partner por mensaje"]
  E2 --> E3["Etapa 3 — Futuro, condicional<br/>P2: Solution Partner propio"]
```

| Etapa | Cuándo | Qué se hace | Criterio de salida |
| :- | :- | :- | :- |
| **1. Piloto** | M1–M4 | Los negocios del propietario se conectan por nuestro Embedded Signup **sin** `solution_id`. Cada WABA se crea en **ARS** y el propietario carga su medio de pago en WhatsApp Manager. La plataforma **mide** costo por organización desde los webhooks de estado (US-153). Las conexiones quedan con `billing_mode = owner_paid` | Pilotos operando; medición validada contra la factura de Meta de un mes |
| **2. Línea de crédito de un partner** | En paralelo al piloto; **lista antes del primer cliente externo (US-005)** | (a) Pedir cotización por escrito a **Gupshup** (primera opción) e **Infobip** (segunda) con los criterios de aceptación de abajo. (b) Firmar y crear la Multi-Partner Solution. (c) Configurar el Embedded Signup de producción con el `solution_id`. (d) Implementar los límites de gasto (regla 12). (e) Validar de punta a punta con una WABA de prueba del propietario: línea compartida, mensaje cobrado al partner, envío por Cloud API, webhooks y coexistencia | Validación de punta a punta aprobada; precio de US-004 actualizado con el recargo real |
| **3. Solution Partner propio** | Evaluación, no compromiso | Reevaluar cuando se cumpla alguna condición: el recargo del partner supera el costo de operar la línea propia; el partner limita el producto; o la plataforma alcanza la elegibilidad de Tech Partner (2.500 mensajes diarios y 10 cuentas activas) y Meta abre la postulación | ADR nuevo |

**Criterios de aceptación de un Solution Partner para la etapa 2 [Propuesta]:**

1. Comparte su línea de crédito con los clientes dados de alta con nuestro `solution_id`, sin que el cliente cargue un medio de pago.
2. **Nuestra app envía por Cloud API** (la solución permite "Only me" o ambas apps). Si el partner exige enviar por su API, el costo de cambiar el adaptador entra en la comparación y se revisa este ADR.
3. **Sin cargo fijo por número** ni mínimo mensual que rompa la rentabilidad (DEC-0008).
4. Soporta coexistencia con nuestro Embedded Signup.
5. Moneda de la línea compatible con las WABAs (ARS o USD) y forma de pago viable desde Argentina.
6. Condiciones de salida por escrito: aceptación de la baja de la solución, plazo y traspaso de la línea de crédito.
7. Acuerdo de tratamiento de datos (DPA): el partner accede a los activos del cliente. Lo revisa US-021.
8. Factura detallada por WABA, para conciliar con la medición propia (US-153).

**Pilotos del propietario después de la etapa 2 [Propuesta]:** siguen en `owner_paid`. Pasarlos a la línea del partner obliga a compartir la línea con WABAs que no se dieron de alta con el `solution_id` y, si la línea no admite ARS, a migrar la moneda. No aporta valor mientras sean negocios propios. La validación de la etapa 2 se hace con una WABA de prueba. Ver **[Pregunta] Q2**.

### Por qué esta transición

1. **Cumple DEC-0006 sin esperar a Meta:** hacerse Solution Partner es largo, sin requisitos publicados y poco viable para una empresa nueva. La Multi-Partner Solution es la vía oficial de Meta para que un Tech Provider use la línea de crédito de otro.
2. **No tira trabajo:** la integración directa, el Embedded Signup y el adaptador son los mismos en las tres etapas. Cambian el `solution_id` en la configuración del alta, el `billing_mode` de la conexión y quién recibe la factura.
3. **Costo:** con el volumen medio del piloto, el recargo de Gupshup (USD 12–25 por mes) es entre 5 y 10 veces menor que el de Twilio (~123) y más de 10 veces menor que el cargo fijo de 360dialog (~300).
4. **El piloto no paga intermediarios:** son negocios del propietario y P1 alcanza.

### Diseño del adaptador (módulo `channels`, ADR-0001)

```mermaid
sequenceDiagram
  participant Meta as Meta (Cloud API)
  participant API as proceso api
  participant DB as PostgreSQL
  participant W as proceso worker
  Meta->>API: POST /webhooks/whatsapp (X-Hub-Signature-256)
  API->>API: HMAC-SHA256(cuerpo crudo, app secret), comparación en tiempo constante
  alt firma inválida
    API-->>Meta: 401 y métrica, sin persistir el cuerpo
  else firma válida
    loop por cada entry/change del lote
      API->>DB: platform.resolve_channel_route(provider, phone_number_id) → organization_id
      alt ruta activa y campo admitido
        API->>DB: transacción con el tenant (RLS): INSERT evento (clave única) + encolar job
      else sin ruta, o campo history / smb_app_state_sync
        API->>API: registrar solo IDs, tipo y conteo; métrica; descartar sin persistir contenido
      end
    end
    API-->>Meta: 200 si todas las entradas quedaron persistidas o descartadas; 5xx si alguna falló
    W->>W: procesar el job en transacción con su tenant (RLS)
  end
```

**Contratos y reglas [Propuesta]:**

1. **Un webhook por app de Meta y por entorno.** La API separa el lote y resuelve el tenant por cada `entry`/`change` con `platform.resolve_channel_route(provider, phone_number_id)` (ADR-0001, C3/SEC-002). Cada entrada se persiste y encola en su propia transacción. Un `phone_number_id` desconocido se registra sin contenido, con métrica y alerta, y se descarta. Si alguna entrada falla, se responde 5xx y Meta reintenta.
2. **Verificación de firma antes de parsear**, sobre el cuerpo crudo. El verify token del `GET` se compara en tiempo constante. Ningún log contiene el cuerpo del webhook.
3. **Idempotencia de entrada:** clave única por evento (`wamid` para mensajes; `wamid` + estado para estados; ID de evento para `account_update`).
4. **Envío idempotente:** cada mensaje saliente se crea primero como `outbound_message` y se envía desde un job. Reintentos con backoff y tope, solo ante errores transitorios. El texto que confirma una acción sale del resultado real de la herramienta (plan §7.1).
5. **Límite de envío por número:** token bucket por conexión; 20 mps en coexistencia.
6. **Ventana de 24 h:** fuera de la ventana solo plantillas aprobadas (US-052). Decisión determinista.
7. **Coexistencia, suscripciones:** se suscriben `messages`, `smb_message_echoes` y `account_update`. **No** se suscriben `history` ni `smb_app_state_sync` (DEC-0007). Un `smb_message_echoes` se registra como mensaje humano. **[Pregunta para `business-analyst`, abierta]** ¿Una respuesta humana desde el celular pausa al asistente en esa conversación, y por cuánto tiempo?
8. **Historial y contactos (DEC-0007):** no se importan. La plataforma **no llama** a `smb_app_data`. La guía de alta (US-006, US-170) le indica al negocio que **no** comparta el historial en la app. **Riesgo a verificar en el spike de M1:** Meta dice que si no se sincroniza en 24 h el negocio debe repetir el alta. Si el spike muestra que la llamada es obligatoria para que la conexión quede activa, se llama con el mínimo necesario y todo lo que llegue por `history` o `smb_app_state_sync` **se descarta en el borde, sin persistir ni encolar** (solo se cuentan los eventos). Como las suscripciones son por app, esa decisión vale para todos los clientes.
9. **Desconexión:** `account_update` con `PARTNER_REMOVED` desactiva la conexión, borra el token y avisa al propietario. Si la WABA usaba la línea del partner, se pide al partner que deje de compartirla.
10. **Medición (US-153):** los webhooks de estado traen la categoría y si el mensaje fue cobrable. Se guarda por organización y se estima el costo con la tarifa vigente versionada. Es la base para controlar el gasto (regla 12), conciliar con la factura (de Meta en la etapa 1, del partner en la etapa 2) y fijar el precio (US-004).
11. **Modo de facturación por conexión [nuevo]:** `whatsapp_connections.billing_mode` ∈ {`owner_paid`, `partner_credit_line`, `own_credit_line`}. Regla determinista en el alta: una organización que no está marcada como piloto interno **solo** puede conectarse con `partner_credit_line` y con el `solution_id` configurado. Si el alta no cumple, la conexión no se activa. El marcado de piloto interno es una operación de plataforma auditada, no del cliente.
12. **Límites de gasto por organización [nuevo, consecuencia de DEC-0006]:** la plataforma paga lo que envía cada negocio, así que el control económico se aplica en `channels`, **fuera del modelo**, antes de cada envío cobrable:
    - Asignación mensual por organización y por categoría (marketing, utility, servicio excedente), que define el plan (US-004).
    - Al 80 % se avisa al propietario del negocio. Al 100 % se bloquean las plantillas de marketing; utility y servicio siguen hasta un tope duro configurable, con alerta a la plataforma.
    - Interruptor global de la plataforma ante un gasto diario anómalo (p. ej. 3 veces el promedio de 7 días), que pausa los envíos de marketing de todas las organizaciones.
    - Las respuestas dentro de la ventana de 24 h no se bloquean por debajo del tope duro: cortar la atención al cliente es peor que el costo.
    - Los umbrales son configuración de plataforma y cada cambio se audita.

**Modelo de datos mínimo [Propuesta, se detalla en US-014]:**

| Tabla | Campos clave | Notas |
| :- | :- | :- |
| `platform.channel_routes` (definida en ADR-0001) | `provider`, `waba_id`, `phone_number_id`, `organization_id`, `channel_account_id`, `status` | Sin cambios. Tabla de plataforma, sin datos personales ni tokens; unicidad global; solo accesible por funciones (C3, C5) |
| `whatsapp_connections` | `id`, `organization_id`, `branch_id` (opcional), `waba_id`, `phone_number_id`, `display_phone_number`, `mode` (`coexistence` · `cloud_only`), `status` (`pending` · `active` · `disconnected` · `error`), **`billing_mode`**, **`partner_solution_id`** (nulo en `owner_paid`), **`waba_currency`**, `token_ciphertext`, `token_key_version`, `connected_at`, `disconnected_at` | RLS por `organization_id`. `CHECK`: `partner_credit_line` exige `partner_solution_id` |
| `channel_inbound_events` | `id`, `organization_id`, `provider_event_key` (único), `type`, `received_at`, `processed_at`, `payload` cifrado o con retención corta | RLS. Nunca contiene `history` ni `smb_app_state_sync` |
| `outbound_messages` | `id`, `organization_id`, `conversation_id`, `wamid`, `status`, `category`, `billable`, **`estimated_cost_minor`**, **`cost_currency`**, **`price_version`**, `attempts`, `last_error_code` | Idempotencia de envío y medición |
| `messaging_allowances` **[nuevo]** | `organization_id`, `period` (mes), `category`, `allowance`, `used`, `hard_cap` | RLS. Se actualiza en la misma transacción que crea el `outbound_message`; el bloqueo de fila evita sobrepasar el límite con envíos concurrentes |
| `platform.messaging_price_versions` **[nuevo]** | `id`, `country`, `category`, `currency`, `unit_price_minor`, `valid_from`, `source` | Tabla de plataforma de solo referencia, sin datos de tenants. Precios de Meta y recargo del partner, versionados |

**Migración y reversión:** todas son tablas o columnas nuevas, aditivas, sin datos previos (no hay código ni datos reales). `billing_mode` se crea `NOT NULL` con `CHECK` y sin valor por defecto, para que ningún alta quede en un modo implícito. Reversión: `down` que elimina columnas y tablas mientras no haya datos reales; después, expand/contract (ADR-0001).

**Tokens por organización [Propuesta, sin cambios]:** el business token se obtiene en el servidor y nunca pasa por el navegador ni por el modelo. Se guarda cifrado (AES-256-GCM, cifrado de sobre) con clave maestra en el gestor de secretos (ADR-0004) y versión de clave. Solo `channels` lo descifra. Una app de Meta distinta por entorno. **Novedad:** el system user token de la plataforma que haga falta para la Multi-Partner Solution (suscripciones de webhooks `partner_solutions` y `account_update`) es un secreto de plataforma, no de tenant: vive en el gestor de secretos como el app secret.

---

## Consecuencias

### Positivas

- Cumple DEC-0006 sin depender de que Meta acepte a la plataforma como Solution Partner.
- La integración técnica no cambia entre etapas: un solo adaptador contra la Cloud API.
- El piloto no paga recargos.
- La medición por organización y los límites de gasto protegen el margen y son la base del precio (US-004) y de los excedentes de consumo de la visión (§8).

### Negativas y costos

- **La plataforma asume el riesgo económico del uso de cada cliente** (es responsable ante el partner por todo lo que se envía con su línea). Mitigación: límites de gasto (regla 12), contrato con el cliente con uso razonable y la posibilidad de dejar de compartir la línea, lo que **corta todo el envío de esa WABA**.
- **Contraparte nueva:** contrato, prepago probable en USD y salida condicionada a la aceptación del partner.
- **Recargo estimado (USD/mes, volumen medio del piloto):** etapa 1: 0. Etapa 2 con Gupshup: 12–25; con Infobip: 25–95 (inferencia de baja confianza); con Twilio como P4: ~123. Todo se suma a la tarifa de Meta (~150–515), que ahora paga la plataforma y debe estar en el precio (US-004).
- **Por negocio y por cada 1.000 mensajes:** Gupshup USD 1–2; Twilio USD 5–10 (cobra en ambos sentidos).
- **Camino crítico:** verificación y App Review (etapa 1) y acuerdo con el partner (etapa 2, antes de US-005).
- **Coexistencia:** 20 mps; pérdida de listas de difusión y dispositivos vinculados; doble emisor humano y asistente.
- **Riesgo de DEC-0007:** si Meta exige la sincronización para completar el alta, la plataforma recibe datos que no quiere y los tiene que descartar en el borde.

### Seguridad (para revisión de `security-engineer`)

- Sin cambios: firma HMAC sobre el cuerpo crudo; tokens cifrados; ruteo por entrada (C3); verificación del alta en servidor (C5). El alta la inicia un usuario autenticado según ADR-0005, con rol de propietario o administrador.
- **Nuevo, abuso económico:** una cuenta comprometida, un prompt injection o un error del asistente que dispara plantillas masivas pasa a costarle a la plataforma. La regla 12 y el interruptor global son controles deterministas fuera del modelo. El asistente no puede enviar marketing sin una autorización configurada por la organización.
- **Nuevo, acceso del partner:** con la Multi-Partner Solution, el Solution Partner tiene acceso a los activos de WhatsApp del cliente. Requiere DPA y que se informe en la política de privacidad (US-021).
- **Nuevo, `billing_mode`:** marcar una organización como piloto interno habilita `owner_paid`. Es una operación de plataforma auditada, sin endpoint para clientes.
- **Nuevo, system user token** de la plataforma para la Multi-Partner Solution: secreto de plataforma con la misma custodia que el app secret (C6).
- **DEC-0007:** `history` y `smb_app_state_sync` nunca se persisten. Prueba: un webhook sintético de cada tipo no genera filas ni jobs.
- Todo mensaje entrante, incluidos `smb_message_echoes`, es contenido no confiable para el asistente.

### Operación y evolución

- Alertas: firmas inválidas, números desconocidos, envíos fallidos, conexiones en `error`, cola atrasada y, **nuevo**, el 80 % y el 100 % de la asignación por organización, el gasto diario anómalo y la diferencia entre la medición propia y la factura mensual mayor al 5 %.
- Precios de Meta versionados: Meta los cambia el primer día de cada trimestre; hay que actualizar `platform.messaging_price_versions` en esas fechas.

---

## Condiciones para revisar esta decisión

- **Ningún Solution Partner cumple los criterios 1–3** (línea compartida, envío por nuestra app, sin cargo fijo): evaluar P4 con el adaptador del BSP, o postergar US-005 y llevar la decisión al propietario.
- El partner elegido cambia precios o condiciones, o el recargo real supera en más de un 50 % lo estimado.
- Meta habilita línea de crédito para Tech Providers o Tech Partners, o publica requisitos de Solution Partner alcanzables: reevaluar la etapa 3.
- El volumen hace que el recargo del partner supere el costo de operar una línea propia.
- La App Review se rechaza o se demora más de lo que tolera el piloto: activar el respaldo por la API del partner y reintentar.
- El spike de M1 muestra que la sincronización de `smb_app_data` es obligatoria: aplicar el descarte en el borde (regla 8) y avisar a `security-engineer`.
- Más de 200 altas por semana: Tech Partner o Meta Business Partner.
- Un piloto necesita más de 20 mps en un número en coexistencia.

---

## Preguntas para el propietario

- **Q1:** ¿Aprobás la transición en tres etapas, con Gupshup como primera opción e Infobip como segunda para la etapa 2? Implica pedir cotización formal y firmar con un partner antes de US-005.
- **Q2:** ¿Los pilotos (pizzería y estética) siguen pagados con tu medio de pago (`owner_paid`) también después de la etapa 2? Recomendación: sí; la línea del partner se valida con una WABA de prueba.
- **Q3:** ¿Qué hace la plataforma cuando un cliente agota los mensajes incluidos en su plan: cobra excedente, bloquea marketing o las dos cosas? Va a US-004; la regla 12 implementa lo que se decida.
- **Q4:** ¿Tenés cómo pagar en USD a un proveedor del exterior (tarjeta corporativa o cuenta) y lo vas a consultar con tu contador? Afecta el prepago al partner y los impuestos sobre ese pago.

---

## Referencias

Consultadas el 2026-12-10. El contenido externo se trató como no confiable. Las páginas de Meta consultadas no muestran fecha de actualización salvo donde se indica.

- Meta, Partners overview (Solution Partner, Tech Provider, Tech Partner; línea de crédito; "lengthy process"): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/overview
- Meta, Managing credit lines (Bill To Party, monedas, revocación, procedimiento nuevo en prueba): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/share-and-revoke-credit-lines
- Meta, Onboarding business customers as a Solution Partner (`waba_currency` con ARS; la línea debe soportar la moneda): https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-customers-as-a-solution-partner/
- Meta, Get started as a Solution Partner (pasos técnicos; no publica requisitos de elegibilidad): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/get-started-for-solution-partners
- Meta, Multi-Partner Solutions (línea compartida por `solution_id`, "Only me / Only my partner", 200 por semana, baja con aceptación): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/multi-partner-solutions
- Meta, Partner-initiated WABA creation (solo Solution Partners; financiada con línea de crédito): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/partner-initiated-waba-creation
- Meta, Upgrade to Tech Partner (2.500 mensajes diarios, 10 cuentas activas, Blueprint): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/upgrade-to-tech-partner/
- WhatsApp Business, Conviértete en socio (solo los Solution Partners extienden línea de crédito; sin requisitos publicados): https://whatsappbusiness.com/es-la/partners/become-a-partner/
- Meta, Get started for Tech Providers: https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/get-started-for-tech-providers
- Meta, Embedded Signup overview: https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/overview
- Meta, Onboarding business customers as a Tech Provider: https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-customers-as-a-tech-provider
- Meta, Onboarding WhatsApp Business app users (coexistencia, `smb_app_data`, 24 h, error 2593109, suscripciones por app): https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users
- Meta, Access tokens: https://developers.facebook.com/documentation/business-messaging/whatsapp/access-tokens
- Meta, Pricing on the WhatsApp Business Platform (tarifas vigentes desde 2026-10-01; ARS desde 2026-04-01; moneda fija al crear la cuenta): https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing
- Meta, Create a webhook endpoint: https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/create-webhook-endpoint
- Gupshup, WhatsApp API self-serve pricing (USD 0,001 por mensaje; sin fecha de vigencia): https://www.gupshup.ai/isv-partners/whatsapp-api/pricing
- Gupshup, Solution Partners & Tech Providers: https://partner-docs.gupshup.io/docs/what-is-sp-tp · Tech Provider onboarding (línea de crédito asignada automáticamente; Solution ID conjunto): https://docs.gupshup.io/docs/tech-providers
- Infobip, WhatsApp pricing (Argentina; "Last updated December 10, 2026"): https://www.infobip.com/whatsapp-business/pricing · Tech Provider program: https://www.infobip.com/docs/whatsapp/tech-provider-program · Coexistence: https://www.infobip.com/docs/whatsapp/manage-integration/coexistence
- Twilio, WhatsApp pricing ("Pricing current as of September 2026"): https://www.twilio.com/en-us/whatsapp/pricing · Tech Provider program FAQ (Meta factura a Twilio; Twilio factura al ISV): https://www.twilio.com/docs/whatsapp/isv/tech-provider-program/faq · Integration guide (API de Twilio; última modificación 2026-03-09 en la página del programa): https://www.twilio.com/docs/whatsapp/isv/tech-provider-program/integration-guide
- 360dialog, Partner pricing: https://docs.360dialog.com/partner/get-started/pricing · Tech Provider program info: https://docs.360dialog.com/partner/get-started/tech-provider-program/tech-provider-program-info

**No verificado:** requisitos y plazos para ser Solution Partner; tarifa oficial de Meta en ARS y USD para Argentina (US-007 P3); si Gupshup o Infobip permiten enviar por Cloud API con nuestra app dentro de una Multi-Partner Solution; si Gupshup soporta coexistencia; si el recargo de Gupshup aplica a mensajes entrantes; condiciones de prepago, moneda de la línea y facturación en Argentina de cada partner; si `smb_app_data` es obligatorio para completar el alta en coexistencia; plazos de verificación y App Review; vigencia del business token.
