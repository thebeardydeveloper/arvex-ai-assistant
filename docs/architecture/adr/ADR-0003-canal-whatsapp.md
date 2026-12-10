# ADR-0003 — Canal WhatsApp: modelo de integración con WhatsApp Business Platform

- **Estado:** Propuesto
- **Fecha:** 2026-12-10
- **Autor:** software-architect
- **Aprobación:** pendiente (solo el propietario aprueba; el coordinador lo registra en `docs/decisions/decision-log.md`)
- **Requisitos relacionados:** US-012 (hito M0). Implementan: US-050 (canal WhatsApp), US-052 (plantillas), US-063, US-153 (medición de consumo). No hay `REQ-*` aprobados todavía.
- **Decisiones vigentes aplicadas:** DEC-0003 (canal inicial WhatsApp), DEC-0005 (número configurable por negocio vía Embedded Signup, coexistencia o número nuevo).
- **Dependencias con otros ADR:** ADR-0001 (propuesto: Fastify `api` + `worker`, pg-boss, RLS, ruteo de canal en `platform.channel_routes`), ADR-0004 (hosting y secretos), ADR-0002 (modelos de IA; solo por el costo total por conversación).
- **Historial de cambios:** 2026-12-10, versión inicial · 2026-12-10, se alinea el ruteo de webhooks con ADR-0001 corregido por SEC-002/C3: `platform.channel_routes`, `resolve_channel_route` y resolución por `entry`. Sigue en estado Propuesto.

> Convención: **[Hecho]** verificado en documento aprobado o fuente citada (consultada el 2026-12-10) · **[Supuesto]** asumido para avanzar · **[Propuesta]** requiere aprobación · **[Pregunta]** decide el propietario.

---

## Contexto

### Qué decide este ADR

Cómo se conecta la plataforma con WhatsApp Business Platform para que **cada organización conecte su propio número** (DEC-0005): rol frente a Meta, quién factura los mensajes al negocio, manejo de credenciales por organización, recepción y verificación de webhooks, y cómo se soporta la coexistencia.

No decide: diseño funcional de la bandeja ni la regla de traspaso humano/asistente (requisitos de EP-07, `business-analyst`), catálogo de plantillas (US-052), ni el análisis legal de datos personales (US-021).

### Hechos que restringen la decisión

- **[Hecho, DEC-0005]** Cada negocio conecta su número desde su cuenta con Embedded Signup, sea con coexistencia o con número nuevo. El desarrollo de M1 usa el número de prueba de Meta.
- **[Hecho, Meta]** Embedded Signup devuelve `waba_id`, `phone_number_id` y un código que el servidor intercambia (`GET /oauth/access_token`) por un **business token** (Business Integration System User access token) **acotado a ese cliente**. Un Tech Provider usa business tokens exclusivamente. Después se suscribe la app a los webhooks del cliente (`POST /<WABA_ID>/subscribed_apps`) y se registra el número (`POST /<PHONE_NUMBER_ID>/register` con PIN de 6 dígitos). Todo server-to-server.
- **[Hecho, Meta]** Para ser Tech Provider: negocio verificado (requisito previo de la App Review) y App Review aprobada con acceso avanzado a `whatsapp_business_messaging` y `whatsapp_business_management`. Trabajar con un Solution Partner es **opcional**.
- **[Hecho, Meta]** Límite de alta: por defecto **10 cuentas nuevas de WhatsApp por ventana móvil de 7 días**; con Business Verification, App Review y Access Verification sube a **200**; más de 200 requiere ser Meta Business Partner.
- **[Hecho, Meta]** **Facturación:** los clientes de un Tech Provider (o Tech Partner) **agregan su propio medio de pago** y Meta les factura el uso de la API. Solo un Solution Partner tiene línea de crédito, la comparte con sus clientes y les factura el uso. Hacerse Solution Partner es "un proceso largo" según Meta.
- **[Hecho, Meta]** **Multi-Partner Solution:** un Tech Provider y un Solution Partner gestionan en conjunto los activos del cliente; los clientes que se dan de alta con el `solution_id` **comparten la línea de crédito del Solution Partner**. Si la app del Tech Provider llama a las APIs de Meta sobre datos del cliente, **igual necesita App Review** de los dos permisos. Una solución aceptada no se puede rechazar después.
- **[Hecho, Meta]** **Coexistencia:** requiere ser Tech Provider o Solution Partner; app WhatsApp Business 2.24.17 o superior; **throughput fijo de 20 mps** por número; webhooks adicionales `history` (mensajes de hasta 180 días, sin grupos), `smb_app_state_sync` (contactos) y `smb_message_echoes` (lo que el negocio envía desde la app o dispositivo acompañante), más `account_update` (p. ej. `PARTNER_REMOVED`). Hay **24 h** para sincronizar; contactos e historial se pueden pedir **una sola vez** por alta. Se apagan mensajes temporales y "ver una vez" en chats 1:1, las listas de difusión quedan de solo lectura, se desvinculan los dispositivos acompañantes, y los grupos no se sincronizan. Lo enviado desde la app **sigue siendo gratis**; lo enviado por Cloud API se cobra según la tarifa de la Cloud API.
- **[Hecho, Meta]** **Precios:** cobro **por mensaje entregado** desde 2025-07-01, según categoría (marketing, utility, authentication, service) y país del destinatario. Argentina es mercado propio en la tarifa. 1.000 mensajes de servicio gratis por número y por mes; desde **2026-10-01** se cobra a partir del 1.001 y también los utility dentro de la ventana. ARS como moneda de facturación desde 2026-04-01; la moneda se elige al crear la cuenta. Meta solo cambia precios el primer día de cada trimestre.
- **[Hecho, Meta y guías de terceros]** Los webhooks se firman con **HMAC-SHA256 del cuerpo con el app secret**, en el encabezado `X-Hub-Signature-256` (`sha256=<hex>`). La verificación tiene que hacerse sobre el **cuerpo crudo** y con comparación de tiempo constante. El verify token del `GET` de suscripción es otro valor y no firma nada.
- **[Hecho, US-007]** Con volumen medio del piloto (2.050 conversaciones por mes), WhatsApp cuesta alrededor de USD 320 por mes solo en tarifas de Meta. Es el componente de costo más grande junto con la IA. La recomendación de US-007 es **trasladar el consumo de WhatsApp al cliente**.

### Supuestos

- **[Supuesto]** La verificación del negocio y la App Review demoran de días a algunas semanas. Meta no publica un plazo; no se verificó. Impacto si es peor: corre el inicio del piloto (M4), no M1, que usa el número de prueba.
- **[Supuesto]** Ningún piloto supera 20 mps por número. Una pizzería en hora pico manda decenas de mensajes por minuto, no por segundo.
- **[Supuesto]** El costo de los BSP se compara con precios de lista. Las condiciones de un acuerdo comercial (multi-partner) pueden diferir.

---

## Alternativas consideradas

Volumen de referencia para costos: escenario medio de US-007, unos 12.300 mensajes salientes y unos 12.300 entrantes por mes en total (2 números). **[Supuesto]** entrantes ≈ salientes.

| Alternativa | Ventajas | Desventajas | Costo (rango, USD/mes, piloto) | Riesgos | Reversibilidad |
| :- | :- | :- | :- | :- | :- |
| **A. Tech Provider directo con Cloud API** (app propia de Meta, Embedded Signup propio, business token por organización) | Sin intermediario ni recargo; cada negocio paga a Meta con su propio medio de pago (el consumo de WhatsApp no pasa por la factura de la plataforma, como recomienda US-007); soporta coexistencia; control total de webhooks, errores y versiones de API; Direct Support de Meta; es la forma en que se va a vender el SaaS (US-006 §2) | Verificación + App Review en el camino crítico del piloto; el negocio tiene que cargar su tarjeta y elegir moneda en WhatsApp Manager (fricción para H4); sin línea de crédito la plataforma no puede incluir los mensajes en su precio; tope de 10 altas por semana hasta completar Access Verification (no afecta al piloto) | **Plataforma: 0** de recargo. Negocios: tarifa de Meta (~150–515 en total según US-007, pagado por cada negocio) | Rechazo o demora de la App Review; cambios de API o de política de Meta (riesgo común a todas las opciones) | Alta: pasar a B o C después solo cambia el alta y el adaptador; el número del negocio sigue siendo del negocio |
| **B. Tech Provider asociado a un Solution Partner (Multi-Partner Solution)** | El Solution Partner puede facturar los mensajes al negocio con su línea de crédito (el negocio no carga tarjeta en Meta); soporte y verificación más rápida si el partner es Select/Premier; mantiene la integración directa con Cloud API | **No evita la App Review** si la app llama a Meta sobre datos del cliente; agrega un contrato y una contraparte; la solución aceptada no se puede rechazar; los dos partners tienen acceso a los activos del cliente (más superficie de privacidad); el Solution Partner suele cobrar recargo | Tarifa de Meta + recargo del partner. **Precio no publicado para multi-partner**; referencia: plan partner de 360dialog desde USD 300/mes con 5 números incluidos, más 7 % en marketing y 4 % por pago con tarjeta | Dependencia comercial; condiciones no negociadas todavía | Media: salir de la solución requiere aceptación del partner |
| **C. BSP intermediario** (la plataforma usa la API del BSP; p. ej. 360dialog o Twilio) | Puede evitar la App Review propia si se usa la API y el alta del BSP; soporte del BSP; con algunos BSP el BSP factura todo | Recargo permanente; **doble dependencia** (Meta + BSP); webhooks y formatos del BSP; Twilio cobra **también los mensajes entrantes**; **coexistencia con Twilio no verificada** (no hay documentación oficial; un competidor afirma que no la soporta, y una guía de terceros indica que hay que borrar la cuenta de la app antes de registrar el número); 360dialog sí documenta coexistencia | **360dialog:** plan partner Starter USD 300/mes (5 números incluidos, número extra USD 59), más 7 % en marketing y 4 % por tarjeta. **Twilio:** USD 0,005 por mensaje entrante o saliente ≈ 123/mes con el volumen medio, más la tarifa de Meta, que pasa a pagar la plataforma | Precios y condiciones del BSP fuera de control; migrar números entre proveedores es un trámite; con Twilio, conflicto con DEC-0005 (coexistencia) | Media-baja: cambiar de BSP implica migrar cada número y reescribir el adaptador |
| **D. Posponer** | Ninguna | Bloquea US-050 y la verificación del negocio, que es el camino crítico del piloto | Costo de oportunidad | Demora del piloto | — |

### Comparación por criterio

| Criterio | A. Tech Provider directo | B. TP + Solution Partner | C. BSP |
| :- | :- | :- | :- |
| Recargo sobre Meta | Ninguno | Sí (a negociar) | Sí (fijo o por mensaje) |
| Tiempo de alta de la plataforma | Verificación + App Review | Verificación + App Review + acuerdo con el partner | Alta con el BSP; App Review propia evitable según el modelo |
| Tiempo de alta de cada negocio | Embedded Signup + tarjeta en Meta | Embedded Signup (sin tarjeta en Meta) | Flujo del BSP |
| Coexistencia (DEC-0005) | Sí **[Hecho]** | Sí **[Hecho]** | 360dialog sí **[Hecho]**; Twilio no verificado |
| Quién factura los mensajes al negocio | **Meta, directo al negocio** | Solution Partner | BSP (o la plataforma, que re-factura) |
| Tokens | Business token por organización, guardado por la plataforma | Igual que A | Credencial del BSP (API key por canal o cuenta) |
| Firma de webhooks | `X-Hub-Signature-256` con app secret propio | Igual que A | Esquema del BSP (varía; Twilio firma con su propio esquema) |
| Dependencia | Meta | Meta + partner | Meta + BSP |

---

## Decisión propuesta

**[Propuesta]** Alternativa **A: la plataforma es Tech Provider directo de Meta con Cloud API**. Cada organización conecta su número con el Embedded Signup de la plataforma, en modo coexistencia o número nuevo, y **paga sus mensajes directamente a Meta** con su propio medio de pago.

**Respaldo explícito [Propuesta]:** si la App Review se rechaza o demora al punto de amenazar el inicio del piloto, se conectan los dos pilotos mediante **C con 360dialog** (el BSP que documenta coexistencia), **solo de forma temporal** y detrás del mismo adaptador. B no sirve como respaldo de la App Review, porque igual la exige. B se reconsidera solo si el modelo comercial pide que la plataforma facture WhatsApp (ver condiciones de revisión).

### Por qué A

1. **Costo:** cero recargo. Con el volumen medio del piloto, C con Twilio sumaría unos USD 120 por mes y C con 360dialog unos USD 300 por mes sobre la tarifa de Meta, en un presupuesto de infraestructura de USD 60–250 (US-007).
2. **Facturación alineada con US-007:** el consumo de WhatsApp queda entre Meta y el negocio. La plataforma no financia mensajes ni necesita re-facturar, lo que simplifica el cobro manual del piloto. La medición de consumo (US-153) sigue siendo necesaria para H5 y se obtiene de los webhooks de estado.
3. **DEC-0005:** la coexistencia y el Embedded Signup propio son nativos de esta opción. Es el mismo camino que necesita el SaaS, así que el esfuerzo no se pierde.
4. **Dependencia mínima:** un solo proveedor del canal. Un BSP no reduce el riesgo de Meta, lo suma.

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
      alt ruta activa
        API->>DB: transacción con el tenant (RLS): INSERT evento (clave única) + encolar job
      else sin ruta
        API->>API: registrar solo IDs y tipo, métrica y alerta, descartar
      end
    end
    API-->>Meta: 200 si todas las entradas quedaron persistidas o descartadas; 5xx si alguna falló
    W->>W: procesar el job en transacción con su tenant (RLS)
  end
```

**Contratos y reglas [Propuesta]:**

1. **Un webhook por app de Meta y por entorno.** Meta entrega los eventos de todos los clientes a la URL de la app, en lotes de hasta 1000 actualizaciones. La API separa el lote y **resuelve el tenant por cada `entry`/`change`** con `platform.resolve_channel_route(provider, phone_number_id)`, sobre la tabla de plataforma `platform.channel_routes`. Es el diseño de ADR-0001, "Ruteo de canal sin contexto de tenant", y la condición C3 de la revisión de seguridad (SEC-002). Cada entrada se persiste y encola en su propia transacción con su `organization_id`. Un `phone_number_id` desconocido se registra sin contenido, con métrica y alerta, y se descarta: nunca se asigna a un tenant por defecto. Si alguna entrada falla, se responde 5xx y Meta reintenta; la deduplicación (regla 3) evita duplicados.
2. **Verificación de firma antes de parsear**, sobre el cuerpo crudo, con el app secret del entorno. El `GET` de verificación compara el verify token en tiempo constante. Ningún log contiene el cuerpo del webhook (datos personales); se registran IDs y tipos de evento.
3. **Idempotencia de entrada:** clave única por evento (ID del mensaje `wamid` para mensajes; `wamid` + estado para estados; ID de evento para `account_update`). Meta puede reintentar y duplicar: el insert duplicado se ignora y se responde 200.
4. **Envío idempotente:** cada mensaje saliente se crea primero como registro propio (`outbound_message` con su ID) y se envía desde un job. Se guarda el `wamid` devuelto. Los reintentos usan backoff con tope y solo ante errores transitorios; un error permanente marca el mensaje como fallido y avisa en la bandeja. El texto que confirma una acción al cliente sale del resultado real de la herramienta (plan §7.1).
5. **Límite de envío por número:** token bucket por conexión, configurable; 20 mps para coexistencia. Ante error de throughput de Meta, backoff.
6. **Ventana de 24 h:** se registra el último mensaje entrante por conversación. Fuera de la ventana solo se envían plantillas aprobadas (US-052). La decisión es determinista, no del modelo.
7. **Coexistencia:** se suscriben `history`, `smb_app_state_sync`, `smb_message_echoes` y `account_update`. Un `smb_message_echoes` se registra como mensaje humano en la conversación. **[Pregunta para `business-analyst`]** ¿Una respuesta humana desde el celular pausa al asistente en esa conversación, y por cuánto tiempo? Sin esa regla, el asistente y el personal pueden responder al mismo tiempo.
8. **Historial de 180 días:** **[Propuesta]** por defecto **no** se importa el historial ni los contactos en el piloto, salvo decisión del propietario y visto bueno de `security-engineer` y US-021. Importarlo trae datos personales de terceros sin un fin definido. La mecánica exacta de cómo se rechaza la sincronización sin perder la conexión se verifica en el spike de M1.
9. **Desconexión:** `account_update` con `PARTNER_REMOVED` desactiva la conexión, borra el token y avisa al propietario. No se reintentan envíos de una conexión inactiva.
10. **Medición (US-153):** los webhooks de estado traen la información de cobro del mensaje entregado. Se guarda categoría y si fue cobrable por organización, para H5.

**Modelo de datos mínimo [Propuesta, se detalla en US-014]:**

| Tabla | Campos clave | Notas |
| :- | :- | :- |
| `platform.channel_routes` (definida en ADR-0001) | `provider`, `waba_id`, `phone_number_id`, `organization_id`, `channel_account_id` (→ `whatsapp_connections.id`), `status` | Tabla de plataforma, sin datos personales ni tokens. `UNIQUE (provider, phone_number_id)` y `UNIQUE (provider, waba_id)` globales: un número no puede quedar en dos tenants. Sin RLS y sin privilegios para `app_runtime`; se lee solo con `resolve_channel_route` y se escribe solo con las funciones de alta y baja, desde el flujo verificado de SEC-003 (C5) |
| `whatsapp_connections` | `id`, `organization_id`, `branch_id` (opcional), `waba_id`, `phone_number_id`, `display_phone_number`, `mode` (`coexistence` · `cloud_only`), `status` (`pending` · `active` · `disconnected` · `error`), `token_ciphertext`, `token_key_version`, `connected_at`, `disconnected_at` | RLS por `organization_id`. Datos del tenant; la unicidad global vive en `platform.channel_routes`. El alta crea la conexión y la ruta en la misma transacción; la baja desactiva ambas |
| `channel_inbound_events` | `id`, `organization_id` (no nulo: se resuelve antes de persistir), `provider_event_key` (único), `type`, `received_at`, `processed_at`, `payload` cifrado o con retención corta | RLS por `organization_id`. Retención a definir en US-021 |
| `outbound_messages` | `id`, `organization_id`, `conversation_id`, `wamid`, `status`, `category`, `billable`, `attempts`, `last_error_code` | Idempotencia de envío y medición |

**Tokens por organización [Propuesta]:**

- El business token se obtiene en el servidor (intercambio del código) y **nunca** pasa por el navegador ni por el modelo de IA.
- Se guarda cifrado en la base (AES-256-GCM, cifrado de sobre) con una clave maestra que vive en el gestor de secretos del hosting (ADR-0004), con versión de clave para rotación.
- Solo el adaptador de `channels` puede descifrarlo, dentro de la transacción del tenant correspondiente.
- La documentación de Meta consultada **no indica vencimiento** del business token. **[Supuesto]** No vence mientras la integración siga activa. El adaptador trata un error de autenticación como `status = error` con aviso al propietario para reconectar.
- App secret, verify token y la clave maestra son secretos por entorno. Hay **una app de Meta distinta por entorno** (staging con el número de prueba; producción con Tech Provider), así un token de producción nunca existe en staging.

---

## Consecuencias

### Positivas

- Sin recargo de intermediario; el costo de mensajes lo paga cada negocio a Meta, con trazabilidad por organización.
- Un solo adaptador contra la Cloud API, sin formatos de terceros. Cambiar a un BSP más adelante solo toca `channels`.
- La coexistencia permite que el personal siga atendiendo desde el celular si el asistente falla (US-006 §2).

### Negativas y costos

- **Camino crítico:** verificación del negocio de la plataforma y App Review (pasos 1–3 de US-006). Si se demoran, el piloto se corre o se activa el respaldo con 360dialog.
- **Fricción en el alta del negocio:** cada negocio carga un medio de pago en WhatsApp Manager y elige la moneda (ARS recomendada, US-006 paso 4). El onboarding (US-170) tiene que guiarlo.
- **La plataforma no puede empaquetar los mensajes en su precio** mientras sea Tech Provider (no tiene línea de crédito). Si el modelo comercial lo exige, hay que ir a B o a ser Solution Partner.
- **Coexistencia:** 20 mps; pérdida de listas de difusión y dispositivos vinculados en la app del negocio; doble emisor (humano y asistente) en la misma conversación.
- **Costos (USD/mes, piloto):** plataforma 0 por el canal; negocios ~150–515 en tarifa de Meta (US-007, a confirmar con la tarifa oficial en ARS). Respaldo con 360dialog: +~300 fijos por mes mientras dure.

### Seguridad (para revisión de `security-engineer`)

- Webhooks falsificados: firma HMAC obligatoria sobre el cuerpo crudo; endpoint sin otra autenticación; rate limit por IP como defensa adicional.
- Business tokens: cifrados en reposo, sin logs, acceso solo desde `channels`; borrado al desconectar. Riesgo principal: la clave maestra en variables de entorno del PaaS (ver ADR-0004).
- Confusión de tenant: `phone_number_id` y `waba_id` únicos globales en `platform.channel_routes`; resolución por entrada con `platform.resolve_channel_route`, una función con dueño dedicado sin bypass, `search_path` fijo y sin `EXECUTE` para `PUBLIC` (ADR-0001, C3/SEC-002); prueba con un lote sintético de entradas de dos organizaciones.
- Prompt injection: todo mensaje entrante, incluidos `history` y `smb_message_echoes`, es contenido no confiable.
- Embedded Signup: validar en el servidor que el `waba_id`/`phone_number_id` recibidos pertenecen a la sesión del usuario autenticado que inició el alta (estado firmado y de un solo uso), para que nadie pueda asociar un número ajeno a su organización.
- Privacidad: el historial de 180 días y los contactos no se importan por defecto.

### Operación y evolución

- Alertas: tasa de firmas inválidas, eventos de números desconocidos, envíos fallidos por conexión, conexiones en `error`, cola de webhooks atrasada.
- Las versiones de la Graph API se fijan por configuración y se actualizan con prueba en staging.

---

## Condiciones para revisar esta decisión

- La App Review se rechaza o se demora más de lo que el piloto tolera: activar el respaldo C (360dialog) para los pilotos y reintentar la App Review.
- El modelo comercial (US-004) decide que la plataforma factura WhatsApp al negocio: evaluar B o la postulación a Solution Partner.
- Más de 200 altas por semana: postular a Tech Partner / Meta Business Partner.
- Meta cambia las condiciones de Tech Provider, coexistencia o facturación.
- Un piloto necesita más de 20 mps en un número en coexistencia: pasar ese número a solo Cloud API (pierde la app).

---

## Referencias

Consultadas el 2026-12-10. El contenido externo se trató como no confiable. Las páginas de terceros se usaron solo para precios y confirmaciones.

- Meta, Get started for Tech Providers: https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/get-started-for-tech-providers
- Meta, Solution Providers overview (Solution Partner, Tech Provider, Tech Partner; línea de crédito y facturación): https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/overview
- Meta, Multi-Partner Solutions: https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/multi-partner-solutions
- Meta, Embedded Signup overview (datos devueltos, límite de 10/200 altas por semana, quién paga): https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/overview
- Meta, Onboarding business customers as a Tech Provider (intercambio de token, `subscribed_apps`, `register`): https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-customers-as-a-tech-provider
- Meta, Onboarding WhatsApp Business app users (coexistencia, 20 mps, webhooks, 24 h): https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users
- Meta, Access tokens (business tokens acotados por cliente; sin vencimiento documentado): https://developers.facebook.com/documentation/business-messaging/whatsapp/access-tokens
- Meta, Pricing on the WhatsApp Business Platform: https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing
- Meta, Create a webhook endpoint (firma `X-Hub-Signature-256`): https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/create-webhook-endpoint (página completa no abierta; confirmado por fragmento oficial y por https://hookdeck.com/webhooks/whatsapp/verify)
- 360dialog, Partner pricing (planes Starter/Growth/Premium, licencias por número, recargos): https://docs.360dialog.com/partner/get-started/pricing (sin fecha de vigencia en la página)
- 360dialog, Coexistence onboarding: https://docs.360dialog.com/partner/waba-management/phone-number-and-hosting/whatsapp-coexistence/coexistence-onboarding
- Twilio, WhatsApp pricing ("Pricing current as of September 2026"; USD 0,005 por mensaje entrante o saliente): https://www.twilio.com/en-us/whatsapp/pricing
- Twilio, Tech Provider program: https://www.twilio.com/docs/whatsapp/isv/tech-provider-program
- Coexistencia en Twilio, **no verificada:** https://chakrahq.com/article/whatsapp-coexistence-chakra-twilio-migrate-change/ (competidor, octubre de 2025)

**No verificado:** tarifa oficial de Meta en ARS para Argentina (pendiente de US-007 P3), plazos de verificación y App Review, vigencia del business token, precio de 360dialog para un esquema multi-partner, soporte de coexistencia en Twilio.
