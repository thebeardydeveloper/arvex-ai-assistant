# US-006 — Guía de alta en WhatsApp Business Platform

- **Estado:** Borrador (guía operativa para el propietario; no es una decisión)
- **Fecha:** 2026-12-10
- **Autor:** coordinador
- **Issue:** #9 (US-006) · relacionado con #14 (US-012, ADR-0003 canal WhatsApp)
- **Fuentes verificadas el 2026-12-10:** ver §7

> Convención: **[Hecho]** verificado en fuente oficial o de proveedor; **[Supuesto]**; **[Propuesta]**; **[Pregunta]**.

---

## 1. Por qué esto va primero

El alta en Meta es el paso de M0 con más espera externa: verificación del negocio, aprobación del nombre visible y, si hace falta, revisión de la app. Ninguno depende de que tengamos código. Conviene arrancarlo ya para que no frene M1.

## 2. La decisión que condiciona todo: ¿qué número usa cada negocio?

Hay tres caminos. Cambian los pasos, el tiempo y el ADR-0003 (directo vs BSP).

| Camino | Qué implica | Requisito técnico | Ventajas | Desventajas |
| :- | :- | :- | :- | :- |
| **A. Número nuevo dedicado** | La pizzería y la estética usan un número nuevo solo para el asistente | Cloud API directo, sin intermediarios | El más rápido y simple; no toca el WhatsApp actual del negocio | Los clientes conocen el número viejo: hay que comunicar el cambio o redirigir |
| **B. Mismo número, coexistencia** | El número actual sigue en la app WhatsApp Business del celular y además se conecta a la API | Ser **Tech Provider** de Meta (alta vía Embedded Signup) o usar un BSP **[Hecho]** | Los clientes no notan cambios; el personal puede seguir respondiendo desde el celular; los mensajes enviados desde la app siguen siendo gratis **[Hecho]** | Requiere verificación del negocio + App Review de Meta; en la app se pierden listas de difusión, mensajes temporales y dispositivos vinculados (WhatsApp Web/Windows) **[Hecho]**; la ventana de 24 h de la app y la de la API no se comparten **[Hecho]** |
| **C. Migrar el número actual a la API** | El número deja de funcionar en la app y pasa solo a la API | Cloud API directo | Mantiene el número | El personal pierde la app en ese número; todo pasa por nuestra bandeja, que en el piloto todavía no existe completa |

**Mi recomendación [Propuesta]:** empezar el desarrollo (M1) con el **número de prueba gratuito** que da Meta, y para el piloto ir por el **camino B (coexistencia)** si los dos negocios hoy atienden por WhatsApp Business en el celular. Motivos:

1. Para vender el SaaS vamos a necesitar igual ser **Tech Provider**: es la forma en que un cliente conecta su propio WhatsApp con Embedded Signup. Hacerlo con los pilotos adelanta un trabajo que no se pierde.
2. La coexistencia baja el riesgo del piloto: si el asistente falla, el personal sigue atendiendo desde el celular como hoy.
3. Valida el onboarding real de un cliente (H4), no uno armado a mano.

Si preferís velocidad sobre todo, el camino A permite tener un piloto conversando sin App Review. Se puede empezar por A y pasar a B después, pero un número que ya está activo en la Cloud API **no se puede convertir a coexistencia** **[Hecho]**: si vas por A, que sea un número que no pensás usar en la app.

**Decisión (DEC-0005, 2026-12-10):** el número es configurable por negocio. Cada organización conecta el suyo desde su cuenta, con coexistencia o con un número nuevo, mediante Embedded Signup. Por eso la plataforma tiene que ser **Tech Provider**, y la verificación del negocio de la plataforma pasa a ser el camino crítico. Los datos de la pizzería y la estética se cargan cuando estén disponibles.

## 3. Pasos comunes a cualquier camino (podés empezar hoy)

### Paso 1 — Portfolio comercial de la plataforma (tu empresa)

Es la cuenta de la empresa que va a operar el SaaS, no la de los pilotos.

1. Entrá a [business.facebook.com](https://business.facebook.com) con tu cuenta personal de Facebook/Meta y creá un **portfolio comercial** (business portfolio) con el nombre legal de la empresa que va a vender el producto.
2. Activá la **verificación en dos pasos** en tu cuenta personal y exigila para todos los administradores del portfolio (Configuración del negocio → Centro de seguridad).
3. Agregá a una segunda persona de confianza como administradora, para no quedar bloqueado si perdés el acceso.

**[Pregunta]:** ¿con qué razón social y CUIT vas a facturar el SaaS? Si todavía no existe la sociedad, la verificación puede hacerse a tu nombre como monotributista o responsable inscripto, pero después cambiarla es trabajoso. Conviene decidirlo antes de verificar.

### Paso 2 — Verificación del negocio (la espera más larga)

En el portfolio: Configuración del negocio → Centro de seguridad → **Iniciar verificación**. Te va a pedir **[Hecho]** datos del negocio, un medio de contacto que Meta confirma y documentos si no encuentra el negocio automáticamente.

Tené a mano **[Supuesto: requisitos habituales; Meta decide qué acepta en cada caso]**:

- Constancia de inscripción en ARCA (ex AFIP) con razón social, CUIT y domicilio.
- Una factura de servicio o extracto bancario con el mismo nombre y domicilio.
- Un sitio web con dominio propio que muestre el nombre del negocio, y un email en ese dominio (Meta suele validar por email del dominio). Si no tenés sitio, una landing simple alcanza.
- El mismo nombre legal escrito igual en todos lados: las diferencias son la causa más común de rechazo.

La verificación es **requisito previo** para la App Review de Tech Provider **[Hecho]**.

### Paso 3 — Cuenta de desarrollador y app de Meta

1. Entrá a [developers.facebook.com](https://developers.facebook.com), registrate como desarrollador con la misma cuenta.
2. Creá una app de tipo **Business** con el caso de uso **WhatsApp**, conectada al portfolio del Paso 1.
3. En WhatsApp → Configuración de la API vas a ver un **número de prueba** y un token temporal. Con eso podés mandar mensajes a hasta 5 números tuyos registrados como destinatarios de prueba. Esto alcanza para todo el desarrollo de M1 sin tocar los números reales **[Hecho: flujo de Get Started de Meta]**.
4. No compartas el token temporal en chats ni lo pegues en el repo. Cuando lleguemos a M1 armamos un usuario de sistema con token permanente guardado en un gestor de secretos.

### Paso 4 — Método de pago y moneda de facturación

En WhatsApp Manager vas a cargar un medio de pago. La **moneda se elige al crear la cuenta y no se cambia fácilmente** (hay APIs de migración, pero es un trámite) **[Hecho]**. Desde abril de 2026 Meta factura en **ARS** para Argentina **[Hecho]**.

**[Propuesta]:** elegí ARS si vas a pagar con una tarjeta o cuenta argentina, para evitar cargos por moneda extranjera. Confirmalo con tu contador antes de cargar el medio de pago.

### Paso 5 — Datos de cada negocio piloto

Para la pizzería y la estética, juntá:

- Nombre visible en WhatsApp (display name). Tiene que coincidir razonablemente con la marca del negocio; Meta lo revisa.
- Categoría, descripción, dirección, horario, sitio web o Instagram.
- Logo cuadrado para el perfil.
- Número a usar según el camino del §2.
- Quién del negocio va a ser administrador de su portfolio (en el modelo SaaS, cada negocio es dueño de su cuenta de WhatsApp y nos da acceso; no al revés).

## 4. Pasos según el camino elegido

### Camino B — Coexistencia (recomendado)

1. Terminar Paso 2 (verificación).
2. **App Review** para Tech Provider **[Hecho]**:
   - Completar en la app: ícono, política de privacidad publicada (URL), categoría.
   - Grabar dos videos: uno mandando un mensaje desde la app y recibiéndolo en WhatsApp, y otro creando una plantilla de mensaje. Sirven grabaciones de pantalla del script cURL de la consola o de WhatsApp Manager.
   - Pedir acceso avanzado a `whatsapp_business_messaging` y `whatsapp_business_management`.
   - Los videos y la política de privacidad los preparo yo con vos cuando llegues a este paso.
3. Implementar Embedded Signup (es parte de US-050 en M1, no de M0).
4. Cada negocio conecta su número desde su celular: la app WhatsApp Business tiene que estar en la versión 2.24.17 o superior; el negocio confirma con un código en el teléfono **[Hecho]**. Hay 24 h para sincronizar contactos e historial de los últimos 180 días **[Hecho]**.

Alternativa si la App Review se demora: conectar los pilotos a través de un BSP que ya sea Solution Partner. Eso es lo que compara el ADR-0003.

### Camino A — Número nuevo

1. Conseguir un número que **no esté registrado en ninguna app de WhatsApp** (chip nuevo o número virtual que pueda recibir SMS o llamada).
2. En WhatsApp Manager → Números de teléfono → Agregar número, con el nombre visible del negocio.
3. Verificar con el código por SMS o llamada.
4. Esperar la aprobación del nombre visible.

### Camino C — Migrar el número existente

Solo si el negocio acepta dejar de usar la app en ese número. Hay que eliminar la cuenta de WhatsApp Business en el celular antes de registrarlo en la API. No lo recomiendo para el piloto.

## 4 bis. MCP oficial de Meta: qué puede hacer Claude por vos

Meta publicó el 2026-09-15 el MCP **WhatsApp Business Tools** (beta, despliegue gradual), con soporte oficial para Claude Code **[Hecho]**. Claude actúa con tu identidad, vía OAuth, sobre los portfolios y apps que administrás. Cada llamada queda registrada y el acceso se revoca en Facebook → Configuración → Integraciones comerciales.

| Paso | ¿Lo hace Claude con el MCP? |
| :- | :- |
| Crear portfolio, verificación en dos pasos, segundo admin | No, lo hacés vos |
| Verificación del negocio | Parcial: Claude la consulta y la inicia; los documentos los subís vos |
| Aceptar los Términos de Servicio de WhatsApp | No, lo hacés vos |
| Crear la app de Meta; App Review de Tech Provider | No |
| Agregar número, enviar y validar el código, registrar el número | Sí. El código llega a tu teléfono y me lo pasás |
| Medio de pago | Parcial. La tarjeta la cargás vos: Claude no ingresa datos de pago |
| Token permanente (usuario de sistema) | No: Claude te da el link y lo generás vos |
| Plantillas de mensajes y webhooks | Sí (webhooks recién en M1, cuando exista el servidor) |
| Coexistencia y nombre visible | La página oficial no lo menciona |

**[Propuesta]:** usarlo después de los pasos 1 a 4, para números, plantillas y webhooks. Antes de registrar un número real, Claude pide confirmación, porque registrarlo en la Cloud API impide la coexistencia después. Meta lo presenta para desarrollo y pruebas: el producto en producción sigue usando la Cloud API directamente.

Instalación (la hacés vos, porque cambia tu configuración e inicia sesión con tu cuenta):

```bash
claude mcp add --transport http --scope user whatsapp_business_tools https://mcp.facebook.com/whatsapp_business_tools
```

Después, en Claude Code: `/mcp` → `whatsapp_business_tools` → autenticar.

Fuentes: [documentación del MCP](https://developers.facebook.com/documentation/mcp/whatsapp-business-tools-mcp), [anuncio de Meta](https://developers.facebook.com/blog/post/2026/09/15/whatsapp-business-messaging-mcp-ai-agent/), [conectar un cliente MCP](https://developers.facebook.com/documentation/mcp/connect-an-mcp-client).

## 5. Qué NO hacer todavía

- No eliminar ni desregistrar el WhatsApp de ningún negocio.
- No registrar en la Cloud API un número que quieras usar con coexistencia (después no se puede convertir).
- No pagar a ningún BSP hasta cerrar el ADR-0003.
- No compartir tokens, contraseñas ni códigos de verificación en el chat del proyecto.

## 6. Checklist de avance

| # | Paso | Quién | Estado |
| :- | :- | :- | :- |
| 1 | Definir razón social y CUIT de la plataforma | Maxi | Pendiente |
| 2 | Crear portfolio comercial + 2FA + segundo admin | Maxi | Pendiente |
| 3 | Iniciar verificación del negocio | Maxi | Pendiente |
| 4 | Cuenta de desarrollador + app Business con WhatsApp | Maxi (te acompaño) | Pendiente |
| 5 | Probar el número de prueba con tu celular | Maxi | Pendiente |
| 6 | Elegir moneda y cargar medio de pago | Maxi | Pendiente |
| 7 | Responder qué número usa cada piloto (§2) | Maxi | Pendiente |
| 8 | Juntar datos de perfil de cada piloto (§3, Paso 5) | Maxi | Pendiente |
| 9 | ADR-0003: directo vs BSP, con la respuesta del paso 7 | Claude | Pendiente |

## 7. Fuentes (consultadas el 2026-12-10)

- Meta, [WhatsApp Cloud API — Get Started](https://developers.facebook.com/documentation/business-messaging/whatsapp/get-started)
- Meta, [Onboarding WhatsApp Business app users (coexistencia)](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users)
- Meta, [Get started for Tech Providers](https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/get-started-for-tech-providers)
- Meta, [Pricing on the WhatsApp Business Platform](https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing)
- Telnyx, [WhatsApp coexistence](https://developers.telnyx.com/docs/messaging/whatsapp/coexistence) (fuente de proveedor, usada solo como confirmación)
