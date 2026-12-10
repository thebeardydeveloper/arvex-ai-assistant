# ADR-0005 — Autenticación y sesiones del panel

- **Estado:** Propuesto
- **Fecha:** 2026-12-10
- **Autor:** software-architect
- **Aprobación:** pendiente (solo el propietario aprueba; el coordinador lo registra en `docs/decisions/decision-log.md`). Requiere revisión de `security-engineer` antes de aprobarse (condición C1).
- **Requisitos relacionados:** US-030 (registro y creación de la organización), US-032 (invitaciones y roles), US-033 (aislamiento entre organizaciones), US-034 (auditoría). Resuelve el hallazgo H-01 de ADR-0001 y SEC-001 de `docs/security/2026-12-10-revision-adr-0001.md`. No hay `REQ-*` aprobados todavía.
- **Decisiones vigentes aplicadas:** DEC-0003 (plan del MVP), DEC-0008 (abre este ADR).
- **Dependencias con otros ADR:** ADR-0001 (propuesto: Fastify, SPA React, PostgreSQL con RLS por transacción, Kysely, roles de base, C2), ADR-0004 (propuesto: Render, región y secretos), ADR-0003 (el alta de WhatsApp la inicia un usuario autenticado con rol suficiente).
- **Historial de cambios:**
  - 2026-12-10 — Versión inicial (Propuesto).

> Convención: **[Hecho]** verificado en documento aprobado o fuente citada (consultada el 2026-12-10) · **[Supuesto]** asumido para avanzar · **[Propuesta]** requiere aprobación · **[Pregunta]** decide el propietario.

---

## Contexto

### Qué decide este ADR

Cómo se autentican los **usuarios del panel** (propietario, administrador y empleado de cada organización): mecanismo y librería o proveedor, sesiones, MFA, recuperación de cuenta, invitaciones, y cómo la identidad se vincula con la organización activa, los roles y la RLS.

No decide: la identificación de clientes finales por WhatsApp o chat web (los autentica el canal); el acceso de soporte de la plataforma a datos de clientes (se diseña aparte; en la fase 1 no existe un "superadministrador" con bypass); SSO empresarial (fuera del MVP); el proveedor de email transaccional (pendiente, ver Q3).

### Requisitos que lo motivan (SEC-001, mínimos)

1. Sesión de servidor o token opaco en cookie `HttpOnly`, `Secure`, `SameSite=Lax` o `Strict`, con rotación al autenticar, expiración por inactividad y absoluta, y revocación inmediata. Nada de tokens en `localStorage`.
2. `organization_id` activo derivado **en el servidor** de la sesión y de la membresía verificada; nunca de un header, query o body sin verificar.
3. Protección CSRF.
4. MFA para propietario y administrador: opcional en el piloto y obligatoria antes de sumar negocios externos (US-005). Es la recomendación de seguridad; falta la confirmación del propietario (Q2).
5. Límite de intentos y bloqueo progresivo en login, recuperación e invitaciones; invitaciones de un solo uso con expiración.
6. Auditoría (US-034) de login, fallos, cambios de rol y de membresía.
7. Si es un proveedor administrado: ubicación de datos, costo por usuario y portabilidad.

### Restricciones de otros ADR

- **[Hecho, ADR-0001]** Toda verificación pasa por la API Fastify; el panel es una SPA sin acceso a la base. Cada transacción setea `app.organization_id` con `set_config(..., true)`. Roles `app_migrator`, `app_runtime` (sin `BYPASSRLS`) y `app_routing_owner`. Toda tabla de los esquemas de aplicación tiene RLS forzada, salvo una allowlist versionada (C2).
- **[Hecho, ADR-0004]** Render, región Virginia (o Frankfurt según US-021), PostgreSQL 18, secretos en environment groups.
- **[Hecho, plan]** Jerarquía organización → empresa → marca → sucursal → departamento; roles iniciales propietario, administrador y empleado (US-032).

### Hechos verificados (2026-12-10)

**Better Auth (librería TypeScript, se ejecuta dentro de nuestra API)**

- **[Hecho]** PostgreSQL se usa "under the hood via the Kysely adapter". Acepta un `pg` Pool o una instancia de Kysely, admite un esquema propio (`database.schemaName`) y su CLI genera el SQL (`generate`) o lo aplica (`migrate`).
- **[Hecho]** Integración con Fastify mediante una ruta comodín (`/api/auth/*`) que convierte la request a la Fetch API. El resto de las rutas obtiene la sesión con `auth.api.getSession`. Bloquea por defecto las requests de orígenes no incluidos en `trustedOrigins`.
- **[Hecho]** Sesiones en tabla de base. Expiran "after 7 days by default", con renovación configurable (`updateAge`), `freshAge` por defecto de 1 día para operaciones sensibles y revocación de una, de las otras o de todas las sesiones. El caché de sesión en cookie es opcional y la documentación advierte que una sesión revocada puede seguir activa hasta que el caché expire.
- **[Hecho]** Cookies `httpOnly` y `secure` en producción (forzable con `useSecureCookies`); prefijo configurable. La documentación no indica el `SameSite` por defecto ni el uso de prefijos `__Host-`.
- **[Hecho]** Plugin de dos factores: TOTP, OTP por email o SMS y códigos de respaldo de un solo uso. Dispositivo de confianza por 30 días. El desafío se aplica por defecto solo a los endpoints de login con credenciales; la documentación no ofrece MFA obligatoria por rol: hay que implementarla.
- **[Hecho]** Plugin de organizaciones: invitaciones con expiración por defecto de 48 h, roles `owner`, `admin` y `member`, organización activa en la sesión. La documentación no describe cómo `setActive` verifica la membresía.
- **[Hecho] Versiones y avisos de seguridad:** el 2026-11-03 se publicó un release coordinado que corrige 12 advisories (1 crítico, 2 altos, 8 medios y 1 bajo según el boletín de Vercel), con versiones corregidas **1.7.16** y 1.8.0-beta.5. El crítico es del plugin `@better-auth/expo`. Del núcleo hay 4 medios, entre ellos "Revoked sessions can stay valid with secondary storage or the cookie cache"; del plugin de organizaciones, 1 medio. En junio de 2026 hubo otra tanda (p. ej. propiedad de invitaciones de organización, corregido en 1.6.11). También existe un bypass de 2FA por caché prematuro de sesión en cookie (GHSA-xg6x-h9c9-2m83). La mayoría de los avisos afectan plugins opcionales (OAuth, OIDC, magic link, OTP por email, Expo, Electron).
- **[Hecho, no verificado del todo]** La documentación describe `token` en la tabla de sesiones como identificador único y como valor de la cookie, sin mencionar hash. **Probablemente se guarda en claro.** Hay que confirmarlo en el código durante el spike.

**Lucia**

- **[Hecho]** Lucia v3 quedó deprecada (marzo de 2025). El proyecto pasó a ser una guía para implementar sesiones desde cero (tokens con hash SHA-256 en la base).

**Proveedores administrados (precios de lista al 2026-12-10)**

- **[Hecho, Clerk]** Hobby gratis hasta 50.000 usuarios retenidos por mes, **sin MFA**. Pro USD 25/mes (20 anual) con MFA. Organizaciones incluidas: 100 por mes, hasta 20 miembros, roles admin y member. Roles personalizados con el add-on de B2B mejorado: USD 100/mes. Sin residencia de datos regional: datos en EE. UU. El token de sesión es un JWT de 60 segundos renovado desde el navegador; la verificación en el backend es local.
- **[Hecho, Auth0]** Free hasta 25.000 MAU, **sin MFA**, 5 organizaciones. B2B Essentials USD 150/mes por 500 MAU con MFA. Regiones de la nube pública: EE. UU., UE, Australia, Japón, Reino Unido y Canadá. Ninguna en Sudamérica.
- **[Hecho, WorkOS AuthKit]** Gratis hasta 1 millón de MAU, con MFA incluida; USD 2.500 por cada millón adicional. SSO empresarial USD 125 por conexión. Ubicación de datos no publicada en la página de precios (no verificada).
- **[Hecho, Supabase Auth]** Free 50.000 MAU; Pro desde USD 25/mes con 100.000 MAU; MFA básica en todos los planes; MFA por teléfono USD 75/mes. Viene atada a un proyecto de Supabase (otra base PostgreSQL, fuera de Render). Regiones no verificadas en esta revisión.

### Supuestos

- **[Supuesto]** Piloto: menos de 20 usuarios de panel. Con 1 o 2 negocios externos: menos de 50. Un usuario puede pertenecer a más de una organización (p. ej. el propietario con la pizzería y la estética).
- **[Supuesto]** Email y contraseña alcanzan para el MVP. Login social y passkeys son mejoras posteriores.
- **[Supuesto]** Hace falta un proveedor de email transaccional (verificación, recuperación, invitaciones) con cualquier opción salvo los proveedores administrados que envían sus propios emails. Costo esperado USD 0–20/mes en el piloto **[no verificado]**.

---

## Alternativas consideradas

| Alternativa | Ventajas | Desventajas | Costo (USD/mes, piloto → 50 usuarios) | Riesgos | Reversibilidad |
| :- | :- | :- | :- | :- | :- |
| **A. Better Auth dentro de la API Fastify, sesiones en PostgreSQL, plugins mínimos** | Datos y sesiones en nuestra base (misma región, portabilidad total, incluidos los hashes de contraseñas); usa Kysely por dentro (mismo stack de ADR-0001); sesiones de servidor revocables; TOTP y códigos de respaldo listos; sin costo por usuario; menos código de seguridad propio que B | Dependencia grande con muchos avisos de seguridad en 2026, sobre todo en plugins; la MFA obligatoria por rol y el bloqueo progresivo hay que implementarlos; probable token de sesión en claro en la base; integración con Fastify por adaptador Fetch | **0** de licencia + email transaccional (0–20) | Vulnerabilidad en el núcleo; cambios entre versiones menores | Alta: los datos están en nuestra base; reemplazar la librería no obliga a resetear contraseñas si el algoritmo de hash es estándar **[verificar en el spike]** |
| **B. Implementación propia** siguiendo la guía de Lucia (tokens con hash, argon2id, TOTP con una librería chica) | Superficie mínima y exacta; tokens con hash por diseño; sin plugins ajenos | Más código sensible escrito por agentes y revisado por una sola persona: login, recuperación, verificación de email, TOTP, rate limit; más pruebas propias | 0 + email (0–20) + más esfuerzo inicial **[juicio: 1 a 2 semanas más que A]** | Errores de implementación propios | Alta |
| **C. Clerk** | MFA, UI de login, organizaciones e invitaciones resueltas; buen SDK para React | MFA solo en Pro; datos solo en EE. UU.; JWT de 60 s en el navegador que convive con nuestra cookie; organizaciones de Clerk paralelas a nuestra jerarquía; los usuarios viven fuera de nuestra base | **25** (Pro, con MFA) a **125** si hacen falta roles personalizados | Lock-in de identidad; cambios de precio | Baja-media: migrar usuarios depende de exportar hashes **[no verificado]** |
| **D. Auth0** | Maduro; regiones UE o EE. UU.; MFA y organizaciones | El plan gratis no tiene MFA; B2B Essentials **150** por 500 MAU; más configuración (tenant, acciones, reglas) | **150** | Costo desproporcionado para el piloto | Baja-media |
| **E. WorkOS AuthKit** | Gratis hasta 1M MAU con MFA; SSO empresarial disponible si un cliente lo pide | Ubicación de datos no verificada; igual hay que construir nuestra sesión y las membresías; usuarios fuera de nuestra base | **0** (+ 125 por conexión SSO si algún día hace falta) | Dependencia de un tercero en el camino crítico del login | Media |
| **F. Supabase Auth** | Barato; MFA básica | Atado a un proyecto Supabase: segunda base y segundo proveedor fuera de ADR-0004; su modelo está pensado para acceso desde el cliente a la base, contrario a ADR-0001 | 0–25 + una base adicional | Más superficie y más proveedores | Media |
| **G. Posponer** | — | Bloquea US-030 y US-032 (C1) y todo el panel | Costo de oportunidad | Un PR resuelve la autenticación ad hoc | — |

### Comparación por criterio

| Criterio | A. Better Auth | B. Propia | C. Clerk | D. Auth0 | E. WorkOS |
| :- | :- | :- | :- | :- | :- |
| Modelo de sesión | Sesión de servidor en nuestra base, cookie opaca | Igual que A, con token con hash | JWT corto + cookie del proveedor | Tokens del proveedor + sesión propia | Tokens del proveedor + sesión propia |
| Revocación inmediata | Sí (sin caché en cookie) | Sí | ~60 s **[inferencia]** | Depende de nuestra sesión | Depende de nuestra sesión |
| MFA (TOTP) | Plugin; obligatoria por rol a implementar | A implementar | Pro | Planes pagos | Incluida |
| Invitaciones y organización activa | Propias en `identity` (ver decisión) | Propias | Del proveedor (paralelas a nuestra jerarquía) | Del proveedor | Del proveedor |
| Ubicación de datos | La de ADR-0004 | La de ADR-0004 | EE. UU. | EE. UU., UE y otras (sin Sudamérica) | No verificada |
| Portabilidad | Total | Total | Depende de la exportación | Depende de la exportación | Depende de la exportación |
| Costo con 50 usuarios | 0 | 0 | 25–125 | 150 | 0 |

---

## Decisión propuesta

**[Propuesta]** Alternativa **A: Better Auth dentro de la API Fastify**, como **componente de autenticación** (prueba de identidad, sesiones, verificación de email, recuperación y TOTP). Las **membresías, roles, invitaciones y la organización activa** son del módulo `identity` (ADR-0001), bajo RLS. Si `security-engineer` considera inaceptable el historial de avisos o el token en claro, la alternativa es **B** con el mismo diseño de datos y contratos.

### Por qué A

1. **Encaja con ADR-0001:** sesiones de servidor en la misma PostgreSQL, por medio de Kysely, sin un segundo sistema de identidad ni otro proveedor en el camino crítico.
2. **Cumple SEC-001 sin costo por usuario:** cookie opaca, revocación real, TOTP y códigos de respaldo listos.
3. **Ubicación de datos y portabilidad resueltas** por ADR-0004: las credenciales no salen a un tercero, algo que pesa para US-021.
4. **Frente a B:** menos código de seguridad propio. Los avisos de 2026 se concentran en plugins que este diseño **no habilita**.
5. **Frente a C, D y E:** no resuelven la parte difícil (jerarquía, membresías y RLS, que son nuestras de todos modos) y agregan dependencia, datos en otro país y, en C y D, costo por MFA. E queda como opción si un cliente exige SSO empresarial.

### Reparto de responsabilidades

```mermaid
flowchart LR
  SPA[SPA React] -->|cookie de sesión| API
  subgraph API[proceso api — Fastify]
    BA["/api/auth/* — Better Auth<br/>login, logout, verificación de email,<br/>recuperación, TOTP"]
    CTX["platform/http/auth<br/>resuelve sesión → usuario → membresía → contexto"]
    ID["modules/identity<br/>organizaciones, jerarquía, membresías,<br/>roles, invitaciones, organización activa"]
  end
  BA -->|rol app_auth| AUTHDB[("esquema auth<br/>user, session, account,<br/>verification, two_factor")]
  CTX --> BA
  CTX --> ID
  ID -->|rol app_runtime + RLS| DB[("esquemas de aplicación")]
```

### Configuración de Better Auth [Propuesta]

| Aspecto | Valor propuesto | Motivo |
| :- | :- | :- |
| Versión | **≥ 1.7.16**, fijada exacta en el lockfile; avisos de GitHub del repositorio suscriptos; los parches de seguridad no esperan la edad mínima de C7 | Release de seguridad del 2026-11-03 |
| Métodos de login | Solo email y contraseña | Un solo camino: el desafío de 2FA de Better Auth cubre todos los logins |
| Plugins habilitados | Solo `twoFactor` (TOTP y códigos de respaldo) | Los avisos se concentran en plugins |
| Plugins prohibidos sin revisión nueva | `organization`, magic link, OTP por email, OAuth/login social, proveedor OIDC, anónimo, número de teléfono, admin, API key, Expo, Electron | Superficie y avisos de 2026; la organización es nuestra |
| Almacenamiento de sesión | Solo base de datos. **Sin** `secondaryStorage` y **sin** `cookieCache` | Avisos sobre sesiones revocadas que siguen activas y bypass de 2FA por caché |
| Expiración | Deslizante de 7 días (`expiresIn` 7 d, `updateAge` 1 d) y **absoluta de 30 días**, que valida nuestro hook comparando `createdAt` | SEC-001 pide inactividad y absoluta; Better Auth solo trae la deslizante |
| Operaciones sensibles | Sesión "fresca" de **15 minutos** (`freshAge`) o reingreso de contraseña y TOTP para: cambiar contraseña o email, activar o desactivar 2FA, invitar o cambiar el rol de un administrador, transferir la propiedad, conectar o desconectar WhatsApp, cambiar límites de gasto | Reduce el impacto de una sesión robada |
| Cookies | `HttpOnly`, `Secure` siempre (`useSecureCookies`), `SameSite=Lax`, sin `crossSubDomainCookies`, prefijo propio; `__Host-` si la librería lo permite **[verificar]** | SEC-001 y SEC-011 |
| Orígenes | `trustedOrigins` con el origen exacto del panel por entorno | CSRF en los endpoints de Better Auth |
| Contraseñas | Mínimo 12 caracteres, sin reglas de composición, máximo 128; verificar el algoritmo de hash por defecto y su portabilidad en el spike | Práctica habitual; sin dato verificado sobre el algoritmo |
| Base | Esquema `auth`, conexión con un rol propio `app_auth` (ver datos) | Aislar credenciales del resto |
| Rate limit | Rate limiter de Better Auth con almacenamiento en base, reglas más estrictas para login, recuperación y verificación de TOTP; además, bloqueo progresivo por cuenta en nuestro hook (5 fallos en 15 min → espera de 15 min y aviso por email) | SEC-001 punto 5; el bloqueo por cuenta no viene incluido |
| Mensajes de error | Genéricos en login y recuperación (no revelan si el email existe) | Enumeración de usuarios |

### Contexto de cada request [Propuesta]

Plugin `platform/http/auth`, en un `onRequest` de Fastify, para toda ruta del panel salvo `/api/auth/*` y las públicas (webhooks, widget):

1. `auth.api.getSession` con los headers de la request. Sin sesión → 401.
2. Verifica la expiración absoluta. Vencida → revoca y 401.
3. Lee `active_organization_id` de la sesión. Lo escribe **solo** el endpoint de cambio de organización (paso 6).
4. Verifica en `identity` que la membresía `(user_id, organization_id)` existe y está activa, y obtiene rol y alcance (sucursales). Sin membresía → 403 y se limpia la organización activa. **Se verifica en cada request:** una baja o un cambio de rol se aplica en la request siguiente, aunque la sesión siga viva.
5. Política de MFA: si la política vigente exige MFA para el rol y el usuario no tiene 2FA activo, solo se permiten las rutas de alta de TOTP y logout (403 `MFA_ENROLLMENT_REQUIRED`).
6. Construye un `RequestContext` inmutable `{ userId, sessionId, organizationId, role, branchScope }`. `platform/db` abre la transacción con `set_config('app.organization_id', $1, true)` desde ese contexto. **Ningún header, query o body puede fijar la organización.**

Endpoints propios de `identity`:

- `GET /api/me/organizations`: lista las organizaciones del usuario (ver "Membresías sin contexto de tenant").
- `POST /api/session/organization` `{ organizationId }`: verifica la membresía, actualiza `active_organization_id` en la sesión y audita. Si no hay membresía, 403 sin revelar si la organización existe.

**CSRF:** `SameSite=Lax`, más un hook que rechaza toda request mutante (`POST`, `PUT`, `PATCH`, `DELETE`) cuyo `Origin` no esté en la allowlist del entorno, y la API solo acepta `application/json` en rutas del panel (sin formularios simples). Better Auth aplica su propio control de origen en `/api/auth/*`.

### Membresías sin contexto de tenant [Propuesta]

Listar las organizaciones de un usuario (al iniciar sesión o cambiar de organización) es una consulta por `user_id` que cruza organizaciones, igual que el ruteo de canal. Dos opciones; elige `security-engineer`:

- **a) Política adicional de solo lectura (recomendada):** `identity.memberships` tiene la política normal por organización (`USING` y `WITH CHECK`) y una segunda política `FOR SELECT USING (user_id = nullif(current_setting('app.user_id', true), '')::uuid)`. `platform/db` setea `app.user_id` desde el `RequestContext`, nunca desde la request. Solo expone filas propias del usuario, sin escritura. La prueba de catálogo de C2 la registra como excepción documentada.
- **b) Función `SECURITY DEFINER`** con el patrón de C3: requiere un índice de membresías a nivel de plataforma sin RLS (por el mismo problema de `FORCE RLS` de SEC-002). Es más código y una tabla duplicada.

### Roles y permisos [Propuesta]

- Membresía por organización con rol `owner` · `admin` · `employee` (US-032) y alcance opcional por sucursal (`branch_ids`; vacío = toda la organización).
- Permisos como código: un mapa estático rol → permisos en `identity`, y una función `authorize(ctx, permission, resource)` que llama cada servicio de dominio (ADR-0001, regla 6). Las mismas reglas valen para el panel y para las herramientas del asistente.
- RLS garantiza el aislamiento entre organizaciones. El alcance por sucursal se verifica en la aplicación (doble control) y en las pruebas de US-033.
- Reglas: solo un `owner` asigna o quita `admin`; un `admin` solo invita y gestiona `employee`; nadie asigna un rol mayor que el propio; siempre queda al menos un `owner` activo; la transferencia de propiedad es una operación aparte, con sesión fresca y aviso por email a ambas partes.

### Invitaciones (US-032) [Propuesta]

Propias en `identity`, no el plugin de organizaciones:

- Token aleatorio de 32 bytes; se guarda **solo el hash SHA-256**. Enlace `/invite/<organization_id>/<token>`: el `organization_id` (no secreto) permite abrir la transacción con ese tenant y buscar el hash **bajo RLS**, sin funciones que crucen organizaciones.
- Un solo uso: `UPDATE ... SET accepted_at = now() WHERE id = $1 AND accepted_at IS NULL AND revoked_at IS NULL AND expires_at > now()`; si no actualiza filas, la invitación es inválida.
- Expiración de **72 h**; reenviar revoca la anterior.
- Atada al email invitado (normalizado). Para aceptar, el usuario tiene que estar autenticado con **ese** email ya verificado. Si no tiene cuenta, se registra, verifica el email y vuelve al enlace.
- Rate limit por organización (p. ej. 20 invitaciones por día) y por IP en la aceptación.
- Respuesta genérica ante token inválido, vencido o usado.
- Se audita la creación, el reenvío, la revocación y la aceptación.

### MFA [Propuesta]

- TOTP con aplicación autenticadora y 10 códigos de respaldo. Sin SMS (costo y riesgo de SIM swap). Sin OTP por email como segundo factor.
- Política de plataforma versionada en configuración: `optional` en el piloto; `required_for_owner_admin` **antes del primer negocio externo (US-005)**, si el propietario lo confirma (Q2). Se aplica en el paso 5 del contexto.
- "Recordar dispositivo" de Better Auth **deshabilitado** para `owner` y `admin` cuando la MFA sea obligatoria. Para `employee`, permitido por 30 días.
- Activar, desactivar o regenerar códigos requiere sesión fresca y se avisa por email.

### Recuperación de cuenta [Propuesta]

- **Contraseña:** enlace por email de un solo uso, válido 30 minutos. Al restablecer, se revocan todas las sesiones y se avisa por email. Respuesta genérica exista o no la cuenta.
- **Pérdida del segundo factor:** primero, los códigos de respaldo. Sin códigos, un procedimiento manual de soporte: otro `owner` de la organización confirma, o soporte de la plataforma verifica la identidad por un canal acordado; se desactiva el 2FA, se exige alta nueva en el siguiente login, se revocan las sesiones y se audita. **Nunca** se desactiva la MFA solo con acceso al email, porque eso anularía el segundo factor si el email está comprometido.

### Auditoría (US-034) [Propuesta]

- Eventos de cuenta sin organización (login correcto o fallido, bloqueo, logout, recuperación, 2FA, revocación de sesiones): tabla `auth.security_events` (`user_id` o email con hash, tipo, IP truncada, user agent resumido, fecha). Se escribe desde los hooks de Better Auth y desde nuestro plugin.
- Eventos de organización (cambio de organización activa, invitaciones, roles, membresías, transferencia de propiedad): módulo `audit`, bajo RLS.
- Nunca se registran contraseñas, tokens, códigos TOTP ni el contenido de la cookie (redacción en pino, SEC-004 y SEC-011).

### Datos, roles de base y migraciones [Propuesta]

| Elemento | Detalle |
| :- | :- |
| Esquema `auth` | Tablas de Better Auth (`user`, `session` con el campo adicional `active_organization_id`, `account`, `verification`, `two_factor`, `rate_limit`) y `security_events`. **Sin RLS**: no son datos de un tenant (un usuario puede estar en varias organizaciones). Entran en la allowlist de la prueba de catálogo de C2 |
| Rol `app_auth` | `LOGIN`, sin `BYPASSRLS`, sin ser dueño de tablas; DML solo sobre el esquema `auth`. Es el único rol con acceso a ese esquema. Credencial propia en el gestor de secretos (`DATABASE_URL_AUTH`) |
| `app_runtime` | **Ningún privilegio** sobre `auth`. El plugin de contexto obtiene la sesión por la API de Better Auth, no por SQL directo |
| `identity.memberships` | `organization_id`, `user_id`, `role`, `branch_ids`, `status`, `created_at`, `revoked_at`. RLS por organización + política de lectura propia (opción a). FK compuestas `(organization_id, ...)` según C2 |
| `identity.invitations` | `id`, `organization_id`, `email_normalized`, `role`, `branch_ids`, `token_hash` (único), `invited_by`, `expires_at`, `accepted_at`, `accepted_by`, `revoked_at`. RLS por organización |
| Migraciones | El SQL de las tablas de Better Auth se genera con su CLI (`generate`) y se **versiona como una migración más** de ADR-0001, aplicada por `app_migrator`. Nunca `migrate` en runtime. Cada actualización de Better Auth que cambie el esquema pasa por el mismo camino |
| Reversión | Tablas nuevas sin datos reales hasta M4: `down` las elimina. Después, expand/contract |

`user_id` en `identity` es una referencia lógica al `auth.user.id`, **sin FK entre esquemas**, para que `app_runtime` no necesite privilegios sobre `auth`. La consistencia la mantienen el flujo de alta y una tarea de verificación periódica.

### Contratos expuestos al panel [Propuesta]

| Endpoint | Dueño | Notas |
| :- | :- | :- |
| `/api/auth/sign-up/email`, `/sign-in/email`, `/sign-out`, `/verify-email`, `/forget-password`, `/reset-password`, `/two-factor/*`, `/list-sessions`, `/revoke-session(s)` | Better Auth | Rutas exactas según la versión fijada |
| `GET /api/me` | `identity` | Usuario, organización activa, rol, estado de MFA y si la política la exige |
| `GET /api/me/organizations` | `identity` | Lista por la política de lectura propia |
| `POST /api/session/organization` | `identity` | Cambio de organización activa con verificación |
| `POST /api/organizations` | `identity` | US-030: crea la organización y la membresía `owner` en una transacción; requiere email verificado |
| `POST /api/invitations`, `POST /api/invitations/:id/resend`, `DELETE /api/invitations/:id`, `POST /api/invitations/accept` | `identity` | US-032 |
| `PATCH /api/members/:userId`, `DELETE /api/members/:userId` | `identity` | Cambios de rol y bajas con las reglas de roles |

Los esquemas de entrada y salida son Zod en `packages/contracts` (ADR-0001). Ningún esquema acepta `organizationId` como fuente de autorización, salvo el cambio de organización, que lo verifica.

---

## Consecuencias

### Positivas

- Cumple los siete puntos de SEC-001 con sesiones de servidor revocables y organización activa derivada en el servidor.
- Credenciales en nuestra base y en la región de ADR-0004: portabilidad total, sin un tercero en el login ni transferencia adicional de datos.
- Membresías, roles e invitaciones en un solo lugar (`identity`), con la misma RLS que el resto del dominio.
- Costo de licencia cero y sin costo por usuario.

### Negativas y costos

- **Dependencia con historial de avisos frecuentes.** Mitigación: plugins mínimos, versión fijada, avisos suscriptos y actualización de seguridad prioritaria. Es un costo de mantenimiento permanente.
- **Código propio adicional:** expiración absoluta, MFA obligatoria por rol, bloqueo progresivo, invitaciones, membresías y auditoría. Estimación de juicio: 1 a 2 semanas de desarrollo con pruebas, dentro de US-030 y US-032.
- **Probable token de sesión en claro en la base:** quien lea `auth.session` (dump, backup, rol comprometido) puede usar sesiones vigentes. Mitigaciones: rol `app_auth` exclusivo, backups cifrados (ADR-0004), expiración absoluta de 30 días. Si `security-engineer` lo objeta, se evalúa un hook de hash o la alternativa B.
- **Costos (USD/mes):** licencia 0; infraestructura incremental ~0 (misma base, una conexión más); email transaccional 0–20 (pendiente, Q3). Para comparar: Clerk 25–125, Auth0 150, WorkOS 0.
- **Ubicación de datos:** la de ADR-0004 (Virginia o Frankfurt). Sin transferencia adicional por autenticación, salvo el proveedor de email (que ve direcciones y enlaces).

### Seguridad (para revisión de `security-engineer`)

- Decidir entre las opciones a) y b) de membresías sin contexto de tenant.
- Confirmar si el token de sesión de Better Auth se guarda en claro y si es aceptable con las mitigaciones.
- Validar los valores: 7 días deslizante, 30 días absoluta, 15 minutos de sesión fresca, 72 h de invitación, 30 minutos de recuperación, bloqueo 5 en 15 minutos.
- Revisar la lista de plugins prohibidos y la política de actualización de la dependencia (relación con C7).
- Pruebas mínimas que pide SEC-001: usuario de la organización A con identificadores de B recibe 403 o 404 y la base no devuelve filas de B; una sesión revocada falla en la request siguiente; una baja de membresía corta el acceso en la request siguiente; una request mutante con `Origin` ajeno es rechazada; una invitación usada, vencida, revocada o aceptada por otro email es rechazada; con la política `required_for_owner_admin`, un administrador sin TOTP solo accede al alta de TOTP; el contexto de tenant no puede fijarse por header, query ni body.
- El endpoint SSE de la bandeja (SEC-010) usa el mismo plugin de contexto.

### Operación y evolución

- Alertas: picos de logins fallidos, bloqueos, recuperaciones y desactivaciones de 2FA.
- Login social, passkeys o SSO empresarial: se agregan como métodos nuevos con revisión de seguridad; el modelo de membresías no cambia. Si un cliente exige SSO empresarial, WorkOS (E) puede sumarse solo para eso.

---

## Condiciones para revisar esta decisión

- Better Auth publica un aviso Crítico o Alto en el núcleo o en `twoFactor` sin corrección rápida, o los avisos de los componentes habilitados superan la capacidad de actualizarlos: evaluar B.
- `security-engineer` objeta el token en claro y no hay un hook viable: B.
- Un cliente o normativa exige SSO empresarial, SCIM o certificaciones de identidad: sumar E solo para esos clientes o migrar.
- Cambio de mantenedores o de licencia de Better Auth.
- La cantidad de usuarios o el soporte de cuentas (recuperaciones manuales) crece al punto de justificar un proveedor administrado.

---

## Preguntas para el propietario

- **Q1:** ¿Aprobás Better Auth con plugins mínimos (A), con B como alternativa si seguridad objeta?
- **Q2:** ¿Confirmás MFA opcional en el piloto y obligatoria para propietario y administrador antes del primer negocio externo (US-005)? Recomendación: sí.
- **Q3:** Falta elegir un proveedor de email transaccional (verificación, recuperación e invitaciones). ¿Ya usás alguno? Si no, se propone en US-150 con costo de USD 0–20 por mes.
- **Q4:** ¿Aceptás sesiones de 7 días deslizantes con un máximo de 30 días? Más cortas son más seguras pero obligan a loguearse más seguido.

---

## Referencias

Consultadas el 2026-12-10. El contenido externo se trató como no confiable.

- Better Auth, Fastify integration: https://www.better-auth.com/docs/integrations/fastify
- Better Auth, PostgreSQL adapter (Kysely por dentro, `schemaName`, CLI): https://www.better-auth.com/docs/adapters/postgresql
- Better Auth, Session management (7 días, `freshAge`, caché en cookie, revocación): https://www.better-auth.com/docs/concepts/session-management
- Better Auth, Cookies: https://www.better-auth.com/docs/concepts/cookies
- Better Auth, Two-factor plugin: https://www.better-auth.com/docs/plugins/2fa
- Better Auth, Organization plugin (48 h, roles, `setActive`): https://www.better-auth.com/docs/plugins/organization
- Better Auth, Database (campo `token` de la sesión): https://better-auth.com/docs/concepts/database
- Vercel, "Better Auth November 2026 security release" (2026-11-03; 12 avisos; 1.7.16): https://vercel.com/kb/bulletin/better-auth-november-2026-security-release
- Better Auth, Security update June 2026: https://better-auth.com/blog/security-update-june-2026
- GitLab Advisory Database, better-auth (p. ej. GHSA-xg6x-h9c9-2m83): https://advisories.gitlab.com/pkg/npm/better-auth/
- Lucia, migración desde v3 (deprecación): https://lucia-auth.com/lucia-v3/migrate · https://github.com/lucia-auth/lucia
- Clerk, Pricing: https://clerk.com/pricing · Security (sin residencia regional): https://clerk.com/security · How Clerk works (JWT de 60 s): https://clerk.com/docs/guides/how-clerk-works/overview
- Auth0, Pricing: https://auth0.com/pricing · Public cloud service endpoints (regiones): https://auth0.com/docs/troubleshoot/customer-support/operational-policies/public-cloud-service-endpoints
- WorkOS, Pricing: https://workos.com/pricing
- Supabase, Pricing: https://supabase.com/pricing
- Revisión de seguridad de ADR-0001 (SEC-001, C1): `docs/security/2026-12-10-revision-adr-0001.md`

**No verificado:** si Better Auth guarda el token de sesión en claro; el `SameSite` por defecto y el soporte de `__Host-`; el algoritmo de hash de contraseñas por defecto y su portabilidad; la API exacta para actualizar un campo adicional de la sesión desde nuestro endpoint; cómo exportan hashes de contraseñas Clerk, Auth0 y WorkOS; la ubicación de datos de WorkOS y las regiones de Supabase; los precios del proveedor de email transaccional.
