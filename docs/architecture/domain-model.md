# Modelo de dominio y datos del núcleo multi-tenant (US-014)

- **Estado:** Propuesto
- **Fecha:** 2026-12-13
- **Autor:** software-architect
- **Historia:** US-014 (issue #16), hito M0. Depende de ADR-0001, ADR-0003, ADR-0004 y ADR-0005, aprobados en DEC-0009.
- **Consumido por:** US-015 (`docs/architecture/assistant-tools-contract.md`) y las historias de M1 a M3: US-030 a US-034, US-040 a US-046, US-050, US-052, US-060 a US-063, US-070 a US-072, US-080 y US-081, US-090 a US-096, US-100 y US-101, y en forma de esbozo US-110 a US-114 y US-130 a US-132.
- **Condiciones de seguridad que implementa o habilita:** C2 (SEC-005), C3 (SEC-002), C5 (SEC-003), C6 (SEC-004), C8 (SEC-006), C10 (SEC-014, SEC-019), C13 (SEC-018), C15 (SEC-023), C17 (SEC-025), y SEC-009, SEC-010 y SEC-020.
- **Revisión de seguridad:** `docs/security/2026-12-13-revision-us-014-015.md`: **Aprobado con observaciones**, con objeción bloqueante condicionada SEC-026/C18 sobre las migraciones 0001 y 0006. Las correcciones de SEC-026 a SEC-039 y de las condiciones C18 a C25 están incorporadas en esta versión (ver §17, Historial). Pendiente: reverificación de SEC-026 por `security-engineer` y aprobación del propietario.

> Convención: **[Hecho]** sale de un documento aprobado o de una fuente citada · **[Supuesto]** asumido para avanzar · **[Propuesta]** requiere aprobación · **[Pregunta]** la decide el propietario.

---

## 1. Alcance y criterios

Este documento define entidades, relaciones, estados, claves, reglas de integridad y políticas RLS del núcleo. **No** define pantallas, textos ni valores de negocio que todavía no se decidieron (por ejemplo, la anticipación de los recordatorios o la retención). Cuando una historia tiene una pregunta abierta, el modelo intenta admitir cualquier respuesta razonable sin cambiar el esquema. Las preguntas que sí cambian el esquema están en §15.

Criterios de diseño:

1. **Aislamiento en la base.** Toda tabla de negocio lleva `organization_id`, RLS habilitada y forzada, y referencias compuestas `(organization_id, id)`. La aplicación también filtra (doble control, ADR-0001).
2. **Una sola fuente de verdad por dato.** Por ejemplo, los horarios de la sucursal viven en `scheduling`, y el conocimiento del negocio los lee de ahí, sin copiarlos.
3. **Estados explícitos** con `CHECK` y transiciones hechas por servicios de dominio. Los invariantes que protegen dinero, disponibilidad o aislamiento se aseguran en la base, no solo en el código.
4. **Mínimo para el corte piloto, sin bloquear la evolución.** Se modela la jerarquía completa, pero la interfaz de la fase 1 solo expone organización y sucursal. Pedidos y tareas quedan esbozados.

---

## 2. Convenciones técnicas

| Tema | Convención |
| :- | :- |
| Esquemas | Uno por módulo de ADR-0001: `identity`, `audit`, `customers`, `knowledge`, `scheduling`, `conversations`, `channels`, `assistant`, `ai` (módulo `ai-gateway`), `usage`, y en M3 `orders`, `tasks` y `automations`. Además `platform` (tablas de plataforma sin tenant), `auth` (Better Auth, ADR-0005) y `pgboss` (cola, ADR-0001). La prueba de catálogo de C2 recorre todos los esquemas de aplicación |
| Identificadores | `uuid` generado con `uuidv7()`, nativo de PostgreSQL 18 **[Hecho, docs de PostgreSQL 18]**. Es ordenable por tiempo, lo que favorece los índices de tablas de eventos. Los IDs nunca se usan como secreto |
| Clave primaria de tablas de tenant | **`PRIMARY KEY (organization_id, id)`** **[Propuesta]**. Toda consulta ya filtra por organización (RLS), así que el índice compuesto sirve igual que uno por `id`. Además, todas las FK hacia la tabla quedan compuestas sin un `UNIQUE` adicional. Excepción: `identity.organizations`, con `PRIMARY KEY (id)` |
| Claves foráneas | Siempre compuestas: `FOREIGN KEY (organization_id, branch_id) REFERENCES identity.branches (organization_id, id)`. **[Hecho, docs de PostgreSQL]** Las verificaciones de integridad referencial no aplican RLS, así que la FK compuesta es lo que impide en la base que una fila de A apunte a una fila de B (SEC-005, punto 3). Las FK opcionales usan `MATCH SIMPLE` (por defecto): si la columna de referencia es nula, no se verifica |
| Borrado | En el dominio no hay `DELETE` físico salvo para datos derivados o temporales. Las entidades de configuración pasan a `status = 'archived'` o `'inactive'`. El borrado de datos personales es anonimización (§7.3). FK con `ON DELETE RESTRICT` por defecto |
| Fechas y horas | Instantes en `timestamptz` (UTC). Reglas locales (horarios, excepciones, feriados) en `date` y `time` sin zona, interpretados siempre en la zona IANA de la sucursal. Las reservas guardan además la zona usada al crearlas (`timezone`), para auditoría y para mostrarlas aunque la sucursal cambie de zona |
| Rangos | `tstzrange` semiabierto `[inicio, fin)`: dos reservas contiguas (una termina 20:00 y otra empieza 20:00) no se superponen (US-095, criterio 3) |
| Importes comerciales | `*_minor bigint` en unidades menores según el exponente ISO 4217 de la moneda, más `currency char(3)`. `platform.currencies` guarda el exponente (ARS = 2, USD = 2). Nunca `float` ni `numeric` sin moneda |
| Costos medidos | `cost_micros bigint` (millonésimas de la unidad) más `currency char(3)`. **[Propuesta]** Una llamada a un modelo cuesta fracciones de centavo; en unidades menores se redondearía a cero. Se agregan en micros y se redondean a unidades menores solo al presentar o facturar. Ver §9 |
| Textos visibles | Nombres y textos que carga el negocio se guardan tal cual, en el idioma en que se cargan. Los textos del sistema son claves ICU traducibles (ADR-0001). `organizations.locale` y `branches.locale` (opcional) definen el idioma; en la fase 1 solo `es-AR` |
| Concurrencia optimista | Las entidades editables desde el panel y por el asistente llevan `version integer NOT NULL DEFAULT 1`. Un `UPDATE ... WHERE version = $n` que no actualiza filas devuelve conflicto |
| Columnas de trazabilidad | `created_at`, `updated_at` y, donde corresponde, `created_by_actor` (`member`, `assistant`, `system`, `platform_ops`) con `created_by_membership_id` opcional. El detalle completo va en `audit.events` |
| Datos personales | Marcados en este documento con **(DP)**. Nunca en payloads de jobs (C8), ni en `NOTIFY` (SEC-010), ni en logs (SEC-011). Las columnas de texto libre con DP son anulables, para poder anonimizarlas. En la base, toda columna (DP) lleva `COMMENT ON COLUMN ... IS 'DP'`; CAT-13 exige que cada columna marcada figure en el plan de exportación y anonimización (§6.3, SEC-037) |

---

## 3. Mapa de entidades

### 3.1 Diagrama del núcleo (M1–M2)

```mermaid
erDiagram
  ORGANIZATION ||--o{ COMPANY : tiene
  COMPANY ||--o{ BRAND : tiene
  BRAND ||--o{ BRANCH : tiene
  BRANCH ||--o{ DEPARTMENT : tiene
  ORGANIZATION ||--o{ MEMBERSHIP : tiene
  MEMBERSHIP ||--o{ MEMBERSHIP_SCOPE : "limita a"
  MEMBERSHIP_SCOPE }o--|| BRANCH : sucursal
  AUTH_USER ||..o{ MEMBERSHIP : "user_id (sin FK)"
  ORGANIZATION ||--o{ INVITATION : emite

  ORGANIZATION ||--o{ CHANNEL_ACCOUNT : conecta
  CHANNEL_ACCOUNT ||--o| WHATSAPP_CONNECTION : detalle
  CHANNEL_ACCOUNT }o--o| BRANCH : "atiende (opcional)"
  PLATFORM_CHANNEL_ROUTE ||..|| CHANNEL_ACCOUNT : "ruta global (sin RLS)"

  ORGANIZATION ||--o{ CUSTOMER : tiene
  CUSTOMER ||--o{ CUSTOMER_IDENTITY : "se identifica por"
  CUSTOMER ||--o{ CONSENT_RECORD : registra
  CUSTOMER ||--o{ CONVERSATION : participa
  CHANNEL_ACCOUNT ||--o{ CONVERSATION : canal
  CONVERSATION }o--o| BRANCH : "asignada a"
  CONVERSATION ||--o{ MESSAGE : contiene
  CONVERSATION ||--o{ HANDOFF : deriva
  MESSAGE ||--o| OUTBOUND_MESSAGE : "envío"

  BRANCH ||--o{ RESOURCE : tiene
  BRANCH ||--o{ WEEKLY_HOURS : horario
  BRANCH ||--o{ DATE_EXCEPTION : excepciones
  ORGANIZATION ||--o{ SERVICE : ofrece
  SERVICE ||--o{ SERVICE_REQUIREMENT : requiere
  SERVICE ||--o{ SERVICE_ELIGIBLE_RESOURCE : "lo presta"
  CUSTOMER ||--o{ BOOKING : reserva
  BOOKING ||--|{ BOOKING_ALLOCATION : ocupa
  BOOKING_ALLOCATION }o--|| RESOURCE : recurso

  CONVERSATION ||--o{ ASSISTANT_TURN : turnos
  ASSISTANT_TURN ||--o{ TOOL_EXECUTION : ejecuta
  ASSISTANT_TURN ||--o{ MODEL_CALL : llama
  TOOL_EXECUTION }o--o| PENDING_ACTION : "propone"
  ORGANIZATION ||--o{ AUDIT_EVENT : audita
  ORGANIZATION ||--o{ SPEND_COUNTER : consume
```

### 3.2 Inventario por módulo

| Módulo (esquema) | Tablas | Hito |
| :- | :- | :- |
| `identity` | `organizations`, `companies`, `brands`, `branches`, `departments`, `memberships`, `membership_scopes`, `invitations` | M1 |
| `auth` (Better Auth) | `user`, `session`, `account`, `verification`, `two_factor`, `rate_limit`, `security_events` | M1 (ADR-0005) |
| `audit` | `events` | M1 |
| `channels` | `channel_accounts`, `whatsapp_connections`, `whatsapp_credentials`, `onboarding_sessions`, `inbound_events`, `outbound_messages`, `message_templates`, `marketing_authorizations` | M1 |
| `customers` | `customers`, `customer_identities`, `privacy_notices`, `consent_records` | M1 (mínimo) / M2 |
| `conversations` | `conversations`, `messages`, `handoffs`, `conversation_notes` (P1) | M1 |
| `assistant` | `assistant_settings`, `autonomy_settings`, `turns`, `tool_executions`, `pending_actions` | M1 (detalle en US-015) |
| `ai` | `model_calls` | M1 |
| `usage` | `spend_limits`, `spend_counters`, `usage_records` | M1 |
| `scheduling` | `weekly_hours`, `date_exceptions`, `holiday_policies`, `resources`, `services`, `service_requirements`, `service_eligible_resources`, `bookings`, `booking_allocations` | M2 |
| `knowledge` | `entries` | M2 |
| `orders` (esbozo) | `catalog_items`, `orders`, `order_items` | M3 |
| `tasks` (esbozo) | `tasks` | M3 |
| `platform` (sin tenant) | `channel_routes`, `currencies`, `holidays`, `messaging_price_versions`, `ai_price_versions`, `platform_controls`, `platform_spend_counters`, `organization_creation_counters`, `ops_events` | M1–M2 |

---

## 4. Organización y jerarquía (`identity`)

### 4.1 Decisión de modelado de la jerarquía

El plan pide modelar organización → empresa → marca → sucursal → departamento, y exponer solo organización y sucursal en la fase 1 **[Hecho, plan §3.2]**.

| Alternativa | Ventajas | Desventajas |
| :- | :- | :- |
| **A. Cadena completa obligatoria con una empresa y una marca por defecto, ocultas en la interfaz** | Sin nulos en la cadena; el alcance jerárquico de permisos (futuro) se evalúa siempre igual; cuando se expongan empresas y marcas no hace falta migrar datos reales | Dos filas "por defecto" por organización que el usuario no ve |
| B. Enlaces opcionales (`branches.company_id` y `brand_id` nulos) | Sin filas ficticias | Cada regla de alcance tiene que contemplar nulos; exponer la jerarquía después exige completar datos reales con una migración |
| C. Árbol genérico de unidades (`org_units` con tipo y padre) | Máxima flexibilidad | Abstracción prematura; integridad por tipo más difícil de expresar con constraints |

**[Propuesta] A.** `POST /api/organizations` (US-030) crea en la misma transacción la organización, la membresía `owner`, una empresa `is_default` y una marca `is_default`. Una restricción única parcial garantiza un solo valor por defecto por organización y por empresa.

### 4.2 Tablas

**`identity.organizations`**

| Columna | Tipo | Notas |
| :- | :- | :- |
| `id` | uuid PK | |
| `name` | text NOT NULL | Nombre visible del negocio |
| `status` | text NOT NULL | `active` · `suspended` · `closed`. `CHECK` |
| `country` | char(2) NOT NULL | ISO 3166-1. Fase 1: `AR` |
| `locale` | text NOT NULL | BCP 47. Fase 1: `es-AR` |
| `default_currency` | char(3) NOT NULL | FK a `platform.currencies`. Fase 1: `ARS` |
| `default_timezone` | text NOT NULL | IANA. Valor inicial de cada sucursal nueva |
| `industry_template` | text NULL | `gastronomy` · `appointments`. La plantilla aplicada al crearla (US-100, US-101). Cambiar la plantilla de la plataforma no modifica organizaciones existentes |
| `is_internal_pilot` | boolean NOT NULL DEFAULT false | Habilita `billing_mode = owner_paid` (ADR-0003, regla 11). **Solo** lo cambia la función de operación `platform.set_internal_pilot` (C13). `app_runtime` no tiene `INSERT` ni `UPDATE` sobre esta columna (privilegio por columna): al crear la organización (A3) queda siempre en el `DEFAULT false` (SEC-034). CAT-09 verifica ambos privilegios |
| `created_at`, `updated_at`, `version` | | |

Transiciones de `status`: `active → suspended` (operación de plataforma, por ejemplo por impago o abuso; corta asistente y envíos, el panel queda en solo lectura) · `suspended → active` · `active|suspended → closed` (baja; dispara el proceso de exportación y retención de US-021). `closed` es terminal.

**`identity.companies`**: `organization_id`, `id`, `name`, `legal_name` NULL, `tax_id` NULL (CUIT; sin uso en la fase 1), `country`, `is_default`, `status` (`active` · `archived`). `UNIQUE (organization_id) WHERE is_default`.

**`identity.brands`**: `organization_id`, `id`, `company_id` (FK compuesta), `name`, `is_default`, `status`. `UNIQUE (organization_id, company_id) WHERE is_default`.

**`identity.branches`**

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | |
| `brand_id` | uuid NOT NULL | FK compuesta a `brands` |
| `name` | text NOT NULL | `UNIQUE (organization_id, lower(name)) WHERE status <> 'archived'` |
| `timezone` | text NOT NULL | IANA. La aplicación valida contra la lista permitida; fase 1: `America/Argentina/Buenos_Aires` (US-031) |
| `locale` | text NULL | Si es nulo, el de la organización |
| `currency` | char(3) NULL | Si es nula, la de la organización |
| `address_line`, `city`, `region`, `postal_code` | text NULL | Ubicación pública del negocio (no es DP). `region` sirve para feriados provinciales |
| `phone_public` | text NULL | Teléfono público del local |
| `status` | text NOT NULL | `active` · `inactive` · `archived` |
| `version`, `created_at`, `updated_at` | | |

Transiciones: `active ⇄ inactive` (deja de ofrecer disponibilidad; las reservas existentes siguen) · `active|inactive → archived` (baja). **Regla:** archivar una sucursal con reservas futuras activas falla con el listado de esas reservas; el usuario decide qué hacer con cada una (mismo criterio que US-090, criterio 4). La base lo respalda: no hay `DELETE` y la FK de `bookings` es `RESTRICT`.

**`identity.departments`**: `organization_id`, `id`, `branch_id` (FK compuesta), `name`, `status`. Sin interfaz en la fase 1; existe para que tareas (M3) y alcances futuros puedan referenciarla.

### 4.3 Usuarios, membresías y roles

Coordinación con ADR-0005 **[Hecho]**: Better Auth es dueño de la identidad (`auth.user`, sesiones, credenciales, 2FA). `identity` es dueño de membresías, roles, invitaciones y organización activa. `app_runtime` no tiene privilegios sobre `auth`. `identity.memberships.user_id` es una referencia lógica a `auth.user.id`, sin FK entre esquemas.

**[Propuesta]** Configurar Better Auth con `advanced.database.generateId = "uuid"` para que `auth.user.id` sea `uuid` **[Hecho, docs de Better Auth: la opción existe]**. Así `user_id` es `uuid` en todos lados y la política de SEC-019 puede castear `app.user_id` a `uuid` sin ambigüedad. Si el spike muestra que no conviene, `user_id` pasa a `text` y la política compara texto; no cambia nada más.

**`identity.memberships`**

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | |
| `user_id` | uuid NOT NULL | Referencia lógica a `auth.user.id`. `UNIQUE (organization_id, user_id)` |
| `role` | text NOT NULL | `owner` · `admin` · `employee` (US-032). `CHECK` |
| `scope_mode` | text NOT NULL | `organization` · `branches`. **Sin `DEFAULT`**: se elige siempre en forma explícita. Solo `owner` o `admin` pueden asignar `organization`, y todo cambio de `scope_mode` o de `membership_scopes` se audita (condiciones de seguridad sobre A1). Ver regla de alcance |
| `display_name` | text NOT NULL | (DP) Nombre que ve el resto del equipo en la bandeja y la agenda. Se copia del usuario al aceptar la invitación; evita que `app_runtime` lea `auth` |
| `status` | text NOT NULL | `active` · `suspended` · `revoked` |
| `created_at`, `revoked_at`, `version` | | |

**`identity.membership_scopes`**: `organization_id`, `membership_id`, `branch_id`. `PRIMARY KEY (organization_id, membership_id, branch_id)`; FK compuestas a `memberships` y `branches`.

**Cambio respecto de ADR-0005 [Propuesta, requiere aprobación]:** ADR-0005 describía `memberships.branch_ids` como arreglo y "vacío = toda la organización". Se reemplaza por la tabla `membership_scopes` más `scope_mode`, por dos motivos:

1. Un arreglo de `uuid` no admite FK: una membresía podría quedar con el ID de una sucursal de otra organización, lo que viola C2 (FK compuestas).
2. "Vacío = toda la organización" falla **abierto**: borrar la última sucursal del alcance de un empleado le daría acceso a todas. Con `scope_mode = 'branches'` y cero filas, el empleado no ve ninguna sucursal (falla cerrado). La aplicación exige al menos una fila al asignar `branches`.

Más adelante, el alcance por marca, empresa o departamento se agrega como columnas opcionales en `membership_scopes` con un `CHECK` de "exactamente una no nula", sin cambiar el resto.

**Roles y permisos:** mapa estático rol → permisos en código (ADR-0005). El modelo no tiene tablas de permisos. Reglas que la base respalda:

- Al menos un `owner` activo por organización. El servicio toma `SELECT ... FOR UPDATE` sobre la fila de la organización antes de cambiar roles o dar de baja, cuenta los `owner` activos y rechaza si quedaría en cero. **[Propuesta]** Además, un trigger de restricción diferido (`DEFERRABLE INITIALLY DEFERRED`) verifica la regla al confirmar la transacción, como red de seguridad.
- La membresía se verifica en cada request (ADR-0005, paso 4).

**`identity.invitations`**: como ADR-0005, más `scope_mode`. Conserva `branch_ids uuid[]` porque la invitación no otorga acceso por sí misma: al aceptarla se insertan las filas en `membership_scopes`, donde la FK compuesta valida cada sucursal. Estados derivados: `pending` (sin `accepted_at` ni `revoked_at` y `expires_at > now()`), `accepted`, `revoked`, `expired`. Se revalidan invitador y rol al aceptar (SEC-020).

### 4.4 Políticas especiales de `identity` (SEC-019)

- `memberships`: política normal por organización más una política `FOR SELECT` adicional por `app.user_id`, filtrada por `status = 'active'` (§12.3).
- `organizations`: política normal (`id = current_organization_id()`) más una política `FOR SELECT` para listar las organizaciones del usuario. La lectura se hace por la vista `identity.my_organizations` (`security_invoker = true`) que expone solo `id`, `name` y `status`.

---

## 5. Canales (`channels` y `platform.channel_routes`)

### 5.1 Cuentas de canal

Se separa una cuenta genérica de su detalle por proveedor, para que conversaciones y reglas no dependan del proveedor y para que el chat web (US-051, P1) entre sin FK polimórficas. ADR-0001 ya usa `channel_account_id` en la ruta.

**`channels.channel_accounts`**: `organization_id`, `id`, `type` (`whatsapp` · `webchat`), `branch_id` NULL (sucursal que atiende ese número; nula = toda la organización), `display_name`, `status` (`pending` · `active` · `disconnected` · `error`), `created_at`, `version`.

**`channels.whatsapp_connections`** (de ADR-0003, sin cambios de fondo): `organization_id`, `channel_account_id` (PK compuesta y FK 1:1), `waba_id`, `phone_number_id`, `display_phone_number`, `business_portfolio_id`, `mode` (`coexistence` · `cloud_only`), `billing_mode` (`owner_paid` · `partner_credit_line` · `own_credit_line`, NOT NULL, sin valor por defecto), `partner_solution_id` NULL con `CHECK (billing_mode <> 'partner_credit_line' OR partner_solution_id IS NOT NULL)`, `waba_currency`, `connected_at`, `disconnected_at`. **El token ya no está en esta tabla** (ver `whatsapp_credentials`, SEC-034).

- `business_portfolio_id` se agrega porque los identificadores de usuario de WhatsApp (BSUID) son por portfolio (§6.1). Sale **siempre** de Graph API con el token intercambiado en el alta (C5), nunca del navegador (SEC-036, punto 1).

**`channels.whatsapp_credentials`** (C6, SEC-034) **[Propuesta, recomendada por `security-engineer`]**: `organization_id`, `channel_account_id` (PK compuesta y FK 1:1 a `whatsapp_connections`), `token_ciphertext bytea NOT NULL`, `token_key_version integer NOT NULL`, `created_at`, `rotated_at` NULL. Se separa en una tabla propia para que ningún `selectAll()` sobre conexiones traiga el texto cifrado por accidente.

- Cifrado de sobre en la aplicación con un AEAD. **AAD = codificación canónica de `(organization_id, channel_account_id, token_key_version)`**, con campos de largo fijo (dos UUID de 16 bytes y un entero de 4 bytes). Un texto cifrado copiado a otra fila u otra organización no descifra.
- La clave maestra vive en el gestor de secretos, nunca en la base ni en el repositorio. La base nunca ve el token en claro.
- El descifrado ocurre en **una sola función** del módulo `channels` (p. ej. `channels/credentials.ts#withWhatsAppToken`). Regla de lint: ningún otro archivo selecciona la tabla.
- `app_runtime` tiene `SELECT`, `INSERT` y `UPDATE` (se acepta que lo lea; decisión de `security-engineer` sobre ARQ-014-04). Ninguna vista la incluye. Las respuestas de la API se validan con esquemas de salida que no tienen la columna; una prueba de integración escanea las respuestas y falla si aparece.
- **Regla de `billing_mode`** (ADR-0003, regla 11): `owner_paid` solo si `organizations.is_internal_pilot`. Se verifica en el servicio de alta y con un trigger `BEFORE INSERT OR UPDATE` que lee la organización (misma organización, bajo RLS).

**`channels.onboarding_sessions`** (SEC-003, C5): `organization_id`, `id`, `membership_id` (quién inicia), `state_hash` (SHA-256 del nonce de un solo uso), `expires_at` (p. ej. 10 minutos), `consumed_at`, `result` (`connected` · `rejected_mismatch` · `rejected_duplicate` · `expired`), y los identificadores verificados al consumirla: `verified_waba_id`, `verified_phone_number_id`, `verified_business_portfolio_id` (NULL hasta el consumo). La verificación contra Graph API y el alta de la ruta ocurren en la transacción que consume la sesión. Precisiones de C5 (revisión del 2026-12-13, §3):

1. **Consumo atómico:** `UPDATE ... SET consumed_at = now(), result = ... WHERE organization_id = $o AND id = $s AND consumed_at IS NULL AND expires_at > now() RETURNING ...`. Si no devuelve filas, la sesión no es válida.
2. Al consumir se **revalidan** el usuario y el rol `owner`/`admin` de `membership_id` (membresía activa en esa organización).
3. **Todos** los identificadores (`waba_id`, `phone_number_id`, `display_phone_number` y `business_portfolio_id`) salen de Graph API con el token intercambiado, no del navegador. Se guardan en las columnas `verified_*`.
4. `rejected_duplicate` dispara una alerta de operación.

### 5.2 Ruta global `platform.channel_routes` (C3)

Sin cambios respecto de ADR-0001: `provider`, `waba_id`, `phone_number_id`, `organization_id`, `channel_account_id`, `status` (`active` · `inactive`), `created_at`, `updated_at`. `UNIQUE (provider, phone_number_id)` y `UNIQUE (provider, waba_id)` globales. Sin RLS; `app_runtime` sin privilegios; dueño de funciones `app_routing_owner`.

Funciones (todas `SECURITY DEFINER`, `SET search_path = pg_catalog, platform, pg_temp`, `REVOKE ALL ... FROM PUBLIC` y `GRANT EXECUTE ... TO app_runtime` en la misma migración):

| Función | Uso | Devuelve |
| :- | :- | :- |
| `platform.resolve_channel_route(provider text, phone_number_id text)` | API, por cada `entry` del webhook | `organization_id`, `channel_account_id` de una ruta `active`, o nada |
| `platform.register_channel_route(provider, onboarding_session_id, channel_account_id)` | Solo desde el alta verificada (C5). **Recibe la sesión de alta, no los identificadores** (SEC-030, punto 2). Dentro de la función: lee la sesión con la política `FOR SELECT TO app_routing_owner` de `onboarding_sessions`, filtrada por `platform.current_organization_id()`; exige `result = 'connected'` y `consumed_at = now()` (es decir, consumida **en esta misma transacción**); toma `waba_id` y `phone_number_id` de las columnas `verified_*` de la sesión. La organización de la ruta es siempre la del contexto | `ok`, o error por duplicado (alerta), o error si la sesión no cumple |
| `platform.deactivate_channel_route(provider, phone_number_id)` | Desconexión o `PARTNER_REMOVED`. `UPDATE ... WHERE provider = $1 AND phone_number_id = $2 AND organization_id = platform.current_organization_id() AND status = 'active'` (SEC-030, punto 1) | `ok`, o `not_found` si no actualizó filas, **sin distinguir** si la ruta no existe o es de otra organización |
| `platform.list_active_routes()` | Solo para la conciliación (§5.2.1). `GRANT EXECUTE` a `app_runtime` | Solo `organization_id` y `channel_account_id` de rutas `active`; ningún otro dato |

Regla de lint (SEC-030, punto 3): solo el servicio de alta y el de desconexión de `channels` llaman a `register_channel_route` y `deactivate_channel_route`; solo el job de conciliación llama a `list_active_routes`.

#### 5.2.1 Consistencia y conciliación (SEC-026, punto 3)

- La ruta y la conexión se escriben en la misma transacción (alta y baja).
- **Conciliación rutas → conexiones**, sin lecturas entre organizaciones en una sola consulta: un job de sistema llama a `platform.list_active_routes()` y, por cada par, encola un job con payload `{organization_id, channel_account_id}` (C8). Cada job abre una transacción **como `app_runtime` con el contexto de esa organización** y verifica que la conexión exista y esté activa. Si no, alerta (no corrige solo).
- **Conexiones → rutas:** al conectar un número, se programa un job recurrente de salud por organización (payload generado por el sistema, origen válido de contexto según SEC-005) que verifica en el contexto de esa organización que cada conexión activa tenga ruta activa (vía `resolve_channel_route`). Así no hace falta ninguna lectura de `channels` entre organizaciones.
- Ningún rol tiene `BYPASSRLS` para esto (C18).

### 5.3 Eventos entrantes, mensajes salientes y plantillas

**`channels.inbound_events`** (ADR-0003; SEC-007, C17): `organization_id`, `id`, `provider`, `provider_event_key` (`wamid` para mensajes; `wamid` + estado para estados; ID de evento para `account_update`), `field` (solo valores de la allowlist: `messages`, `smb_message_echoes`, `account_update`, y `partner_solutions` si corresponde; `CHECK` con la lista), `type`, `received_at`, `processed_at`, `processing_status` (`pending` · `processed` · `ignored` · `failed`), `payload_ciphertext` con retención corta (US-021). `UNIQUE (organization_id, provider, provider_event_key)` para deduplicar con `INSERT ... ON CONFLICT DO NOTHING`. **[Supuesto]** La clave incluye la organización porque el evento ya se resolvió por ruta; la retención de claves es de al menos 7 días (reintentos de Meta).

**Procesamiento en el borde (SEC-029, SEC-032 punto 6, SEC-036):** el handler que procesa un evento `messages` o `smb_message_echoes` resuelve la identidad del cliente **antes** de persistir el mensaje y de encolar nada:

1. Si el cliente tiene `assistant_excluded = true`: no se persiste el cuerpo del mensaje ni del eco (ni en `messages` ni en `payload_ciphertext`, que se anula), no se crea ni se actualiza conversación, no se encola turno. Solo se incrementa `customers.excluded_message_count` y `last_seen_at`. `processing_status = 'ignored'`.
2. **Un eco nunca encola un turno.** Solo un mensaje `inbound` con `author_type = 'customer'` puede encolar un turno (la restricción en `assistant.turns` está en US-015 §10).
3. Del webhook se toman solo los campos de la allowlist del parser. `parent_user_id` (BSUID padre) **no se persiste** en ninguna tabla ni en `payload_ciphertext` (se elimina antes de cifrar) y nunca se usa como clave (SEC-036, punto 2).

**`channels.outbound_messages`** (ADR-0003, regla 4; SEC-023): `organization_id`, `id`, `channel_account_id`, `conversation_id`, `message_id` (FK al mensaje del transcript, 1:1), `kind` (`free_text` · `template`), `template_id` NULL, `category` (`service` · `utility` · `marketing` · `authentication` · `unknown`), `origin` (`assistant` · `member` · `automation` · `system`), `status` (`queued` · `sending` · `accepted` · `sent` · `delivered` · `read` · `failed` · `unknown_after_timeout`), `wamid` NULL (`UNIQUE (organization_id, wamid)` parcial), `billable` NULL, `reserved_cost_micros`, `estimated_cost_micros`, `cost_currency`, `price_version_id`, `attempts`, `last_error_code`, `created_at`, `accepted_at`.

Estados del envío:

```mermaid
stateDiagram-v2
  [*] --> queued: transacción de negocio crea el mensaje y encola el job
  queued --> sending: worker toma el job
  sending --> accepted: Meta devuelve wamid
  sending --> queued: error transitorio con certeza de no envío (reintento con tope)
  sending --> failed: error definitivo
  sending --> unknown_after_timeout: timeout sin respuesta
  unknown_after_timeout --> accepted: consulta de estado o webhook confirma
  unknown_after_timeout --> failed: revisión o vencimiento sin confirmación
  accepted --> sent
  sent --> delivered
  delivered --> read
  accepted --> failed: webhook de estado con error
  sent --> failed
```

Regla de SEC-023: `unknown_after_timeout` **nunca** vuelve a `queued` automáticamente.

**`channels.message_templates`** (US-052): `organization_id`, `id`, `channel_account_id`, `name`, `language`, `category` (`utility` · `marketing` · `authentication` · `unknown`), `meta_template_id`, `meta_status` (`pending` · `approved` · `rejected` · `paused` · `disabled`), `components` jsonb (estructura y variables, sin datos de clientes), `last_synced_at`. Solo se envía con `meta_status = 'approved'`; la reserva de costo usa la `category` vigente, y `unknown` se trata como la más cara.

**`channels.marketing_authorizations`** (SEC-023, punto 5; esbozo para M3): `organization_id`, `id`, `template_id`, `max_recipients`, `valid_from`, `valid_until`, `approved_by_membership_id`, `status`. Sin una fila vigente, el asistente y las automatizaciones no pueden enviar plantillas de marketing.

---

## 6. Clientes y consentimiento (`customers`)

### 6.1 Ficha e identidades

**`customers.customers`**

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | |
| `display_name` | text NULL | (DP) Nombre que el cliente dio o que cargó el personal |
| `profile_name` | text NULL | (DP) Nombre de perfil de WhatsApp, tal como llega. No confiable |
| `phone_e164` | text NULL | (DP) Si el canal lo informa. Puede faltar (§7.1) |
| `status` | text NOT NULL | `active` · `erased` |
| `assistant_excluded` | boolean NOT NULL DEFAULT false | Contacto que no es cliente (chats personales en coexistencia, SEC-025 y SEC-029). El asistente nunca responde y **no se guarda el contenido** de sus mensajes (§5.3, procesamiento en el borde). Solo `owner` o `admin` lo marcan o desmarcan, desde el panel; cada cambio se audita (`customer.exclusion_changed`). **[Propuesta para `business-analyst`]** marcarlo también desde la conversación ("no atender este contacto") |
| `excluded_message_count` | integer NOT NULL DEFAULT 0 | Metadato mínimo de contactos excluidos, en lugar del contenido |
| `review_status` | text NOT NULL DEFAULT 'not_required' | `not_required` · `pending_review` · `confirmed_customer`. Solo se usa si el propietario elige el modo de arranque (b) de Q-SEC-4 (§7.3, punto 11) |
| `first_seen_at`, `last_seen_at`, `created_at`, `updated_at`, `version` | | |
| `erased_at` | timestamptz NULL | |

La ficha es **por organización [Supuesto, ver §15 Q2]**: un mismo cliente que va a dos sucursales tiene una sola ficha. El mismo número en dos organizaciones genera dos fichas independientes (US-070, criterio 3).

**`customers.customer_identities`**: `organization_id`, `id`, `customer_id`, `channel_type` (`whatsapp` · `webchat`), `provider_scope` (para WhatsApp, el `business_portfolio_id`), `external_id` (para WhatsApp, el BSUID; para chat web, el ID de visitante), `phone_e164` NULL (DP), `status` (`active` · `superseded`), `superseded_by_id` NULL, `created_at`. `UNIQUE (organization_id, channel_type, provider_scope, external_id)`.

**Identificador del cliente en WhatsApp [Hecho, Meta, "Business-scoped user IDs", consultado el 2026-12-13]:** Meta asigna a cada usuario un BSUID por portfolio de negocio, que llega en `user_id`/`from_user_id` en todos los webhooks de mensajes desde abril de 2026. Si el usuario activa los nombres de usuario de WhatsApp, el número de teléfono **puede no venir** en el webhook. El BSUID cambia si el usuario cambia de número, y Meta avisa con un mensaje de sistema `user_changed_user_id` o `user_changed_number` que trae `previous_user_id`. Las plantillas de autenticación de un toque, cero toques y copia de código necesitan número. Consecuencias para el modelo:

- La clave de identidad es el BSUID, no el teléfono. El teléfono es un atributo opcional.
- El alta concurrente (dos mensajes simultáneos de un número nuevo, US-070 criterio 2) se resuelve con `INSERT ... ON CONFLICT (organization_id, channel_type, provider_scope, external_id) DO NOTHING` seguido de `SELECT`. La ficha se crea en la misma transacción que la identidad.
- Ante `user_changed_user_id`, se crea la identidad nueva con el mismo `customer_id` y la anterior pasa a `superseded`. Nunca se fusionan fichas automáticamente por texto (US-070, criterio 4).

Condiciones de seguridad sobre el BSUID (SEC-036, C25):

1. `provider_scope` (`business_portfolio_id`) sale de Graph API en el alta (C5); el handler lo toma de `whatsapp_connections`, no del webhook.
2. `parent_user_id` no se persiste (§5.3).
3. **Migración de identidad:** solo ante un **mensaje de sistema** de Meta (`user_changed_number` o `user_changed_user_id`) llegado por webhook firmado al mismo canal, y solo si `previous_user_id` existe como identidad `active` en la **misma organización y el mismo `provider_scope`**. Si falta `previous_user_id` o no coincide, se crea una ficha nueva (riesgo residual aceptado: pierde historial y exclusión).
4. **Nunca se asocian fichas por teléfono.** Los números se reciclan; un BSUID nuevo con el mismo `phone_e164` que una ficha existente crea una ficha nueva.
5. El BSUID es (DP): no va en logs de nivel `info`, ni en payloads de jobs (C8), ni al modelo (US-015 §3.1), y se elimina al anonimizar.
6. **Chat web (US-051, P1):** `external_id` es un identificador de visitante controlado por el navegador. Las herramientas sobre reservas propias (`listar_mis_reservas`, `cancelar_reserva`, `modificar_reserva`) no se ofrecen a interlocutores de chat web sin una verificación más fuerte; requiere revisión propia antes de US-051.

### 6.2 Aviso de privacidad y consentimiento (US-072)

El tipo de base legal (aviso o consentimiento expreso) lo decide US-021. El modelo admite ambos:

- **`customers.privacy_notices`**: `organization_id`, `id`, `version`, `locale`, `content_hash`, `content_ref` (texto o referencia al documento), `effective_from`, `status` (`draft` · `active` · `retired`). Una sola `active` por organización y locale.
- **`customers.consent_records`** (solo inserción): `organization_id`, `id`, `customer_id`, `purpose` (`privacy_notice` · `marketing` · `international_transfer`), `action` (`informed` · `accepted` · `declined` · `withdrawn`), `notice_id` NULL, `channel_type`, `evidence_message_id` NULL (mensaje que lo prueba), `recorded_by` (`system` · `member`), `recorded_at`.
- El estado vigente se obtiene de la vista `customers.current_consents` (`security_invoker = true`): el último registro por `(customer_id, purpose)`.
- Marketing exige `accepted` vigente para `purpose = 'marketing'` antes de cualquier plantilla de marketing a ese cliente (lo verifica `channels`).

### 6.3 Borrado y exportación

- **Exportación** (US-072): consulta por `(organization_id, customer_id)` y por las conversaciones del cliente (`conversation_id`). El plan de exportación y anonimización se mantiene en código como una lista de **columnas (DP)** con su vía de llegada al cliente (`customer_id` directo o `conversation_id`). **CAT-13 (SEC-037):** toda columna con `COMMENT 'DP'` tiene que figurar en el plan; si aparece una columna marcada que no figura, falla CI.
- Columnas (DP) ligadas por `conversation_id` que el plan incluye explícitamente: `conversations.messages.body`, `handoffs.summary`, `conversation_notes.body`, `assistant.turns` (si guarda texto), `assistant.tool_executions.input_redacted`/`output_redacted`, `ai.model_calls.input_summary`, `channels.outbound_messages` (referencias), `channels.inbound_events.payload_ciphertext`. Ligadas por `customer_id`: `customers.*` (DP), `customer_identities`, `assistant.pending_actions.input` y `preview`, `scheduling.bookings.customer_note`.
- **Borrado = anonimización [Propuesta; la decisión final es de US-021]:** la ficha queda como `status = 'erased'` con todas las columnas (DP) en nulo; las identidades se eliminan; el texto de los mensajes se anula (`messages.body = NULL`, `redacted_at`); se anulan `handoffs.summary`, `conversation_notes.body`, `bookings.customer_note` y los campos de texto libre de `pending_actions.input` y `preview` (la acción pendiente, si existe, pasa a `cancelled`); los resúmenes de llamadas a modelos y los payloads de eventos de ese cliente se anulan o se purgan; las reservas y pedidos se conservan con el `customer_id` de la ficha anonimizada, para no romper agendas ni estadísticas. La auditoría registra la operación sin copiar el contenido borrado. Prueba: la anonimización de un cliente sintético deja 0 valores no nulos en las columnas (DP) que le pertenecen.
- Copias de seguridad: el dato sigue en backups hasta su vencimiento (30 a 90 días, ADR-0004). Hay que informarlo (US-021).

---

## 7. Conversaciones, mensajes y control (`conversations`)

### 7.1 Conversación

**`conversations.conversations`**

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | |
| `channel_account_id` | uuid NOT NULL | FK compuesta |
| `customer_id` | uuid NOT NULL | FK compuesta |
| `branch_id` | uuid NULL | Se copia de `channel_accounts.branch_id` al crearla. Nula = organización. Un empleado con alcance por sucursales ve las conversaciones de sus sucursales; las de `branch_id` nulo las ve **[Supuesto]** todo el personal de la organización (los pilotos tienen una sucursal). Lo confirma US-060 |
| `status` | text NOT NULL | `open` · `closed` |
| `control_state` | text NOT NULL | `assistant` · `handoff_pending` · `human` |
| `human_source` | text NULL | `panel` · `business_phone`. Obligatorio si `control_state = 'human'` |
| `assigned_membership_id` | uuid NULL | Quién tiene la conversación desde el panel. Obligatorio si `human_source = 'panel'` |
| `assistant_resume_at` | timestamptz NULL | Solo con `human_source = 'business_phone'` (§7.3) |
| `origin` | text NOT NULL | `customer` · `business_phone` · `member` · `automation` |
| `last_inbound_at` | timestamptz NULL | Último mensaje del cliente. Base de la ventana de 24 h (decisión determinista en `channels`) |
| `last_message_at`, `opened_at`, `closed_at` | timestamptz | |
| `close_reason` | text NULL | `inactivity` · `member` · `customer_erased` |
| `control_version` | integer NOT NULL | Concurrencia de toma de control |
| `assistant_involved` | boolean NOT NULL DEFAULT false | `true` desde el primer turno del asistente. Regla de visibilidad de §7.3, punto 10 (SEC-029) |

Restricciones:

- `UNIQUE (organization_id, customer_id, channel_account_id) WHERE status = 'open'`: una sola conversación abierta por cliente y canal. Un mensaje nuevo tras el cierre crea otra conversación; así las métricas de H1 se miden por conversación.
- `CHECK` de coherencia: `control_state = 'human'` ⇔ `human_source IS NOT NULL`; `human_source = 'panel'` ⇒ `assigned_membership_id IS NOT NULL`; `assistant_resume_at IS NOT NULL` ⇒ `human_source = 'business_phone'`.
- Cierre por inactividad: job programado; plazo configurable **[Supuesto: 24 h sin mensajes]**.

### 7.2 Estados de control

```mermaid
stateDiagram-v2
  [*] --> assistant: mensaje del cliente
  [*] --> human_phone: eco desde el celular (el negocio inicia)
  assistant --> handoff_pending: derivar_a_humano · regla · asistente suspendido
  assistant --> human_panel: empleado toma el control
  handoff_pending --> human_panel: empleado toma el control (derivación tomada)
  assistant --> human_phone: eco desde el celular
  handoff_pending --> human_phone: eco desde el celular
  human_phone --> human_phone: otro eco (extiende la pausa)
  human_phone --> human_panel: empleado toma el control
  human_phone --> assistant: vence la pausa · empleado devuelve
  human_panel --> assistant: empleado devuelve (derivación resuelta)
  state "human (panel)" as human_panel
  state "human (business_phone)" as human_phone
```

- **Toma de control atómica** (US-061, criterio 2): `UPDATE conversations SET control_state = 'human', human_source = 'panel', assigned_membership_id = $m, assistant_resume_at = NULL, control_version = control_version + 1 WHERE organization_id = $o AND id = $c AND status = 'open' AND NOT (control_state = 'human' AND human_source = 'panel') RETURNING ...`. Si no actualiza filas, se lee quién la tiene y se muestra.
- **Chequeo al enviar** (US-015): el asistente puede tardar segundos en generar una respuesta. La transacción que crea un mensaje saliente del asistente vuelve a leer `control_state` con `FOR UPDATE`. Si la conversación ya no está en `assistant` (o la pausa por celular sigue vigente), el mensaje no se crea y el turno termina como `skipped`.
- Mientras `handoff_pending`, el asistente **[Propuesta]** no ejecuta herramientas con efectos y solo puede enviar el mensaje fijo de espera. Si sigue respondiendo consultas de información o calla, lo decide `business-analyst` (US-045, pregunta 1); el modelo no cambia.

### 7.3 Regla de coexistencia: respuesta desde el celular [Propuesta, ver §15 Q4]

Contexto **[Hecho, ADR-0003]**: en coexistencia, lo que el negocio escribe desde la app del celular llega como webhook `smb_message_echoes` y se registra como mensaje humano.

Regla propuesta:

1. Un eco en una conversación abierta en `assistant` o `handoff_pending` la pasa a `human` con `human_source = 'business_phone'`, `assigned_membership_id = NULL` y `assistant_resume_at = now() + pausa`.
2. Cada eco posterior **extiende** la pausa (ventana deslizante).
3. Si la conversación está en `human` desde el panel, el eco se registra como mensaje humano y no cambia el control.
4. Un eco sin conversación abierta (el negocio inicia desde el celular) crea la conversación con `origin = 'business_phone'` y control `human`/`business_phone`.
5. La pausa vence sola: se evalúa en forma perezosa al procesar el siguiente mensaje del cliente (`assistant_resume_at <= now()` → vuelve a `assistant` en esa misma transacción y el asistente responde). Un job de limpieza actualiza el estado para la bandeja. No hace falta un job por conversación.
6. Desde el panel, cualquier empleado con acceso puede devolver la conversación al asistente antes de que venza la pausa, o tomarla.
7. **Duración por defecto: 4 horas**, configurable por organización en `assistant.assistant_settings.coexistence_pause_minutes` (mínimo 15 minutos, máximo 24 horas). Motivo: cubre una charla del dueño con un cliente con respuestas espaciadas, y a la vez evita que una conversación quede sin asistente hasta el día siguiente por un mensaje suelto.
8. Un eco cuyo `wamid` coincide con un `outbound_messages.wamid` propio se ignora (no es humano: es un envío de la plataforma).
9. Para clientes con `assistant_excluded`, no se crea conversación ni se persiste contenido (§5.3, procesamiento en el borde, SEC-029). La regla de pausa no aplica.
10. **Visibilidad [Propuesta para `business-analyst`, SEC-029 punto 4]:** las conversaciones con `origin = 'business_phone'` en las que el asistente nunca intervino las ven solo `owner` y `admin`, no los empleados. Se resuelve en la vista de bandeja con la columna `assistant_involved boolean NOT NULL DEFAULT false` de `conversations` (pasa a `true` con el primer turno del asistente). Es una regla de aplicación sobre una columna, sin cambio de RLS.
11. **Modo de arranque en coexistencia [Pregunta Q-SEC-4, pendiente del propietario]:** el modelo admite las dos opciones con la columna `assistant.assistant_settings.coexistence_onboarding_until timestamptz NULL`:
    - (a) el asistente responde a todos desde el día 1 (columna nula);
    - (b) hasta esa fecha (p. ej. alta + 7 días), el asistente **no responde** a contactos nuevos: se crean como `customers.review_status = 'pending_review'` y aparecen en una lista "¿es cliente?" para `owner`/`admin`, que los marca como cliente o como excluido. Mientras estén `pending_review`, sus conversaciones se tratan como las del punto 10 (solo `owner`/`admin`) y no se encolan turnos.

    **Recomendación (coincide con `security-engineer`): (b) para los pilotos.** Si el propietario elige (a), `review_status` queda siempre en `not_required` y hay que informarlo en la guía de alta (US-006/US-170) y en la política de privacidad (US-021).

Alternativas descartadas: (a) no pausar nunca: el asistente y el dueño se pisan en la misma conversación; (b) pausar hasta que alguien devuelva la conversación desde el panel: el dueño que responde desde el celular casi nunca abre el panel, así que el asistente quedaría apagado en esa conversación indefinidamente; (c) pausa fija por el resto del día: depende de la zona y del horario, y es más difícil de explicar.

### 7.4 Mensajes y derivaciones

**`conversations.messages`**: `organization_id`, `id`, `conversation_id`, `direction` (`inbound` · `outbound`), `author_type` (`customer` · `assistant` · `member` · `business_phone` · `system`), `author_membership_id` NULL, `content_type` (`text` · `image` · `audio` · `video` · `document` · `location` · `interactive` · `template` · `reaction` · `unsupported`), `body` text NULL (DP), `media_ref` NULL (referencia, no el binario; la descarga de medios se define en US-050), `provider_message_id` NULL (`wamid`; `UNIQUE (organization_id, provider_message_id)` parcial), `generated_from_tool_execution_id` NULL (los mensajes de confirmación salen del resultado de una herramienta, US-015), `provider_timestamp`, `created_at`, `redacted_at` NULL.

- Los mensajes no se editan: solo se insertan y, para anonimizar, se anula `body`.
- `UNIQUE (organization_id, generated_from_tool_execution_id) WHERE generated_from_tool_execution_id IS NOT NULL`: un solo mensaje de sistema por ejecución, para que el cierre de un turno reintentado no duplique confirmaciones (US-015 §8.2).
- `author_type = 'business_phone'` identifica los ecos. Para el asistente, todo mensaje es contenido no confiable (ADR-0003).

**`conversations.handoffs`** (US-045, US-063): `organization_id`, `id`, `conversation_id`, `reason` (`customer_request` · `no_information` · `low_confidence` · `rule` · `tool_error` · `out_of_scope` · `personal_data_request` · `assistant_suspended` · `other`), `summary` text NULL (DP; generado por el modelo para el personal a partir de contenido del cliente: no confiable, se muestra como texto plano y etiquetado como "resumen automático", SEC-039 punto 5), `status` (`pending` · `taken` · `resolved` · `cancelled`), `created_by` (`assistant` · `member` · `system`), `created_at`, `taken_at`, `taken_by_membership_id`, `resolved_at`.

- `UNIQUE (organization_id, conversation_id) WHERE status = 'pending'`: una derivación pendiente por conversación. Si el cliente la pide tres veces, la herramienta devuelve la existente y no hay un segundo aviso (US-045, criterio 5).
- El aviso al personal se encola **en la misma transacción** que crea la derivación (US-063, criterio 3), con `singletonKey = '<organization_id>:handoff:<handoff_id>'`.
- **La derivación se crea siempre**, aunque el presupuesto de IA o de mensajería esté agotado (SEC-028, punto 7). Si el mensaje de sistema al cliente no se puede enviar por presupuesto, la derivación queda igual y el panel muestra "aviso al cliente no enviado".
- Transiciones: `pending → taken` al tomar el control · `taken|pending → resolved` al devolver al asistente o cerrar · `pending → cancelled` si la conversación se cierra sin atención (queda la métrica).

**`conversations.conversation_notes`** (US-062, P1): `organization_id`, `id`, `conversation_id`, `author_membership_id`, `body` (DP), `created_at`. Nunca se envían al cliente ni al modelo **[Propuesta]**.

---

## 8. Turnos, servicios y reservas (`scheduling`)

### 8.1 Horarios, excepciones y feriados

**`scheduling.weekly_hours`**: `organization_id`, `id`, `branch_id`, `resource_id` NULL, `kind` (`opening` · `booking`), `weekday` (1 = lunes … 7 = domingo, ISO), `start_local` time, `end_local` time, `ends_next_day` boolean, `valid_from` date NULL, `valid_until` date NULL.

- `CHECK (ends_next_day OR end_local > start_local)`: un tramo que termina antes de empezar se rechaza salvo que se declare que cruza la medianoche (responde US-031, pregunta 1, sin cambiar el esquema según la respuesta).
- Varios tramos por día (horario cortado). La aplicación rechaza tramos superpuestos del mismo día y tipo.
- `kind = 'opening'`: horario de atención que se muestra al cliente. `kind = 'booking'`: horario en que se aceptan reservas. **Si una sucursal no tiene filas `booking`, se usan las de `opening`.** Esto responde US-031, pregunta 3, sin bifurcar el modelo.
- `resource_id` no nulo: horario propio de un recurso (por ejemplo, un profesional que trabaja martes y jueves), siempre `kind = 'booking'`. La disponibilidad es la intersección de sucursal y recurso.

**`scheduling.date_exceptions`**: `organization_id`, `id`, `branch_id`, `resource_id` NULL, `local_date` date, `kind` (`closed` · `custom_hours` · `blocked_range`), `start_local`, `end_local`, `ends_next_day`, `reason` text NULL. Prevalece sobre el horario semanal (US-091, criterio 4). `blocked_range` sobre un recurso modela una ausencia parcial (US-094, pregunta 4).

**`platform.holidays`** (sin tenant, allowlist de C2): `country`, `region` NULL (provincia; nula = nacional), `local_date`, `name`, `kind` (`national` · `movable` · `non_working_tourism` · `regional`), `source`, `published_at`. La mantiene la plataforma con un procedimiento versionado (los trasladables cambian cada año). `app_runtime` solo `SELECT`.

**`scheduling.holiday_policies`**: `organization_id`, `branch_id` (PK compuesta), `default_behavior` (`closed` · `open`), `include_regional` boolean. Una excepción por fecha prevalece sobre la política. Esto admite cualquier respuesta a US-091, preguntas 1 a 3.

### 8.2 Recursos y servicios

**`scheduling.resources`**: `organization_id`, `id`, `branch_id`, `type` (`table` · `professional` · `box`; `CHECK` ampliable por migración), `name`, `capacity_min` NULL, `capacity_max` NULL (mesas), `membership_id` NULL (profesional vinculado a un usuario del panel, opcional), `status` (`active` · `inactive` · `archived`), `sort_order`, `version`. `UNIQUE (organization_id, branch_id, id)` como destino de la FK de asignaciones (misma sucursal en la base).

**`scheduling.services`**: `organization_id`, `id`, `branch_id` NULL (nula = todas las sucursales), `name`, `duration_minutes` (> 0), `buffer_after_minutes` (≥ 0; limpieza o preparación, US-090), `price_minor` NULL, `currency` NULL con `CHECK ((price_minor IS NULL) = (currency IS NULL))`, `status` (`draft` · `active` · `inactive` · `archived`), `is_placeholder` boolean (dato de ejemplo de plantilla "a completar": **nunca** se ofrece al cliente mientras sea `true`, US-101 criterio 2), `version`.

**`scheduling.service_requirements`**: `organization_id`, `service_id`, `resource_type`, `quantity` (≥ 1). PK `(organization_id, service_id, resource_type)`. Una sesión de estética que necesita profesional y box tiene dos filas.

**`scheduling.service_eligible_resources`**: `organization_id`, `service_id`, `resource_id`. Si un servicio no tiene filas, lo presta cualquier recurso activo del tipo requerido. Responde US-090, pregunta "¿todos los profesionales hacen todos los servicios?" sin cambiar el esquema.

Reservas de mesa sin servicio: la duración sale de una configuración por sucursal **[Propuesta]** (`scheduling.branch_booking_settings`: `default_table_duration_minutes`, `min_lead_minutes`, `max_lead_days`, `max_active_bookings_per_customer`). Esa tabla también cubre la anticipación mínima y máxima (US-091, pregunta 4) y el tope de reservas futuras por cliente (US-092, pregunta 3). El tope por cliente cuenta las reservas `confirmed` **y** `pending_approval`. Se suma `max_pending_bookings_per_slot` (tope de reservas `pending_approval` por sucursal y franja), para que un cliente o un bot no retenga lugares en masa con el nivel supervisado (SEC-039, punto 1).

### 8.3 Reservas y no superposición

**`scheduling.bookings`**

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | |
| `code` | text NOT NULL | Código corto para el cliente (p. ej. `R-7K3Q`), `UNIQUE (organization_id, code)`. No es secreto ni da acceso |
| `branch_id` | uuid NOT NULL | FK compuesta, `ON DELETE RESTRICT` |
| `customer_id` | uuid NOT NULL | FK compuesta |
| `service_id` | uuid NULL | Turnos |
| `party_size` | integer NULL | Mesas. `CHECK (service_id IS NOT NULL OR party_size IS NOT NULL)` |
| `starts_at`, `ends_at` | timestamptz NOT NULL | Lo que ve el cliente. `CHECK (ends_at > starts_at)` |
| `timezone` | text NOT NULL | Zona de la sucursal al crearla |
| `status` | text NOT NULL | Ver estados |
| `cancellation_reason` | text NULL | `customer` · `staff` · `approval_rejected` · `approval_expired` · `resource_removed` · `branch_archived` |
| `origin` | text NOT NULL | `assistant` · `member` (US-094) |
| `created_by_membership_id` | uuid NULL | Si la creó el personal |
| `source_conversation_id` | uuid NULL | Conversación de origen |
| `creation_key` | text NULL | Clave semántica de idempotencia (§8.4) |
| `customer_note` | text NULL | (DP) |
| `version`, `created_at`, `updated_at`, `cancelled_at` | | |

Estados:

```mermaid
stateDiagram-v2
  [*] --> pending_approval: crear_reserva en nivel supervisado (retiene el lugar)
  [*] --> confirmed: crear_reserva autónoma o desde el panel
  pending_approval --> confirmed: aprobación
  pending_approval --> cancelled: rechazo o vencimiento
  confirmed --> confirmed: modificación (cambia horario o recursos, misma fila)
  confirmed --> cancelled: cancelación
  confirmed --> completed: pasó el horario (job o marca del personal)
  confirmed --> no_show: marca del personal
```

`completed`, `cancelled` y `no_show` son terminales. Una modificación actualiza la misma fila y sus asignaciones en una sola transacción: la reserva vieja y la nueva nunca coexisten y ninguna se pierde (US-093, criterio 2). El historial de cambios queda en auditoría.

**`scheduling.booking_allocations`** (una fila por recurso ocupado):

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | |
| `booking_id` | uuid NOT NULL | FK compuesta a `bookings` |
| `branch_id` | uuid NOT NULL | Igual a la de la reserva |
| `resource_id` | uuid NOT NULL | FK `(organization_id, branch_id, resource_id)` a `resources (organization_id, branch_id, id)`: el recurso es de la misma sucursal |
| `occupied` | tstzrange NOT NULL | `[starts_at, ends_at + buffer)`. `CHECK (NOT isempty(occupied) AND lower_inc(occupied) AND NOT upper_inc(occupied))` |
| `is_active` | boolean NOT NULL | `true` si la reserva está en `pending_approval` o `confirmed` |

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE scheduling.booking_allocations
  ADD CONSTRAINT booking_allocations_no_overlap
  EXCLUDE USING gist (
    organization_id WITH =,
    resource_id     WITH =,
    occupied        WITH &&
  ) WHERE (is_active);
```

Decisión (pendiente en ADR-0001 y US-095) **[Propuesta]**: **constraint de exclusión** sobre las asignaciones, no bloqueo de fila del recurso.

- Cubre reservas multi-recurso (profesional + box, US-095 criterio 2): la transacción inserta las dos asignaciones; si cualquiera choca, falla toda.
- Es la base, no el código, la que garantiza "N pedidos simultáneos → 1 reserva" (US-095, criterio 1). El servicio traduce el error `23P01` (`exclusion_violation`) a `SLOT_UNAVAILABLE` y vuelve a calcular alternativas.
- Una reserva cancelada no bloquea (criterio 5): el predicado `WHERE (is_active)`.
- Se descartó `WITHOUT OVERLAPS` de PostgreSQL 18: **[Hecho, docs de PostgreSQL 18]** equivale a una restricción de exclusión pero no admite `WHERE`, y hace falta excluir las canceladas.
- Se descartó el bloqueo de fila del recurso: depende de que todo camino de escritura tome el bloqueo en el orden correcto; un camino nuevo que lo olvide crea dobles reservas sin que nada falle.
- `is_active` se mantiene sincronizado con un trigger `AFTER UPDATE OF status ON bookings` que actualiza las asignaciones de esa reserva. Una prueba de integración verifica que no exista ninguna asignación activa de una reserva en estado terminal.
- **Fuga lateral:** las violaciones de restricciones no aplican RLS, pero la restricción incluye `organization_id` y el recurso es de una sola organización, así que el error no revela nada de otra.

### 8.4 Idempotencia de reservas

Dos niveles (detalle en US-015):

1. **Reintento técnico del mismo turno:** `assistant.tool_executions` con clave de ejecución única (commit ambiguo de la misma llamada), más la regla de turno de US-015 §8.2: un reintento del job con efectos ya hechos no vuelve a llamar al modelo (SEC-027).
2. **Intención duplicada:** el cliente escribe "sí" dos veces y se generan dos turnos. `bookings.creation_key` = hash de `(organization_id, customer_id, branch_id, starts_at, service_id | party_size)` con `UNIQUE (organization_id, creation_key) WHERE status IN ('pending_approval', 'confirmed')`. Un segundo intento con la misma clave devuelve la reserva existente (US-095, criterio 4). Si la primera se canceló, la clave queda libre. Desde el panel, la clave viene del header `Idempotency-Key`.

---

## 9. Asistente, consumo y límites (`assistant`, `ai`, `usage`, `platform`)

El contrato de ejecución está en `docs/architecture/assistant-tools-contract.md`. Acá solo los datos.

### 9.1 Configuración

**`assistant.assistant_settings`** (una fila por organización): `organization_id` PK, `status` (`active` · `suspended`), `suspended_by` (`member` · `budget` · `platform`) NULL, `suspended_reason`, `suspended_at`, `outbound_automation_suspended` boolean (interruptor por organización de SEC-023: corta todo envío iniciado por el asistente o por automatizaciones y deja la bandeja humana), `coexistence_pause_minutes` (default 240, `CHECK` 15–1440), `coexistence_onboarding_until` timestamptz NULL (Q-SEC-4, §7.3), `max_auto_replies_per_contact_hour` (SEC-023, punto 4), `allowed_link_domains text[] NOT NULL DEFAULT '{}'` (dominios que el texto libre del asistente puede enlazar; solo `owner`/`admin`; SEC-032, US-015 §7.1), `version`.

Reglas de SEC-028 (C20):

- **Techos de plataforma:** `max_auto_replies_per_contact_hour` tiene `CHECK (max_auto_replies_per_contact_hour BETWEEN 1 AND 60)` como techo duro de esquema, y además el orquestador usa `min(valor_org, platform_controls.org_ceilings.max_auto_replies_per_contact_hour)`. La API del panel rechaza con 422 un valor por encima del techo vigente. Todo parámetro futuro que afecte costo pagado por la plataforma sigue el mismo patrón (`CHECK` + `min` con el techo).
- **Suspensiones de plataforma (SEC-028, punto 4; SEC-034):** `app_runtime` no tiene `INSERT` (salvo el valor por defecto) ni `UPDATE` sobre `status`, `suspended_by`, `suspended_reason` ni `suspended_at` (privilegio por columna). Los cambios de suspensión pasan por funciones `SECURITY DEFINER` de `app_ops_owner` (§12.6):
  - `assistant.apply_runtime_suspension(p_action, p_reason)`, invocable por `app_runtime`, sin parámetro de organización (usa el contexto). Acciones permitidas: `member_suspend`, `member_resume` (solo si `suspended_by = 'member'`) y `budget_suspend` (al llegar al 100 % de un límite duro). Rechaza cualquier cambio si `suspended_by = 'platform'`, y `member_resume` si `suspended_by = 'budget'`. La autorización del miembro (`owner`/`admin`) la verifica el dominio antes de invocarla.
  - `assistant.lift_budget_suspension_on_new_period()`, invocable por `app_runtime`: solo levanta `suspended_by = 'budget'` si el período vigente tiene saldo.
  - Suspender o levantar una suspensión de `platform`: solo funciones de operación de `app_platform_ops`.
  - Segunda capa: un trigger `BEFORE UPDATE` rechaza levantar una suspensión `platform` o `budget` si `current_user <> 'app_ops_owner'`. Desde el panel, levantar una de esas suspensiones responde 403.

**`assistant.autonomy_settings`** (US-042): `organization_id`, `id`, `operation_key` (nombre estable de la herramienta, p. ej. `crear_reserva`), `branch_id` NULL (nula = toda la organización; habilita la configuración por sucursal si se decide, US-042 pregunta 3), `level` (`consultative` · `supervised` · `autonomous_restricted`), `updated_by_membership_id`, `updated_at`. `UNIQUE (organization_id, operation_key, branch_id) NULLS NOT DISTINCT`. Sin fila, rige el nivel por defecto de la herramienta.

### 9.2 Ejecución y auditoría del asistente

Tablas definidas en US-015 §6: `assistant.turns`, `assistant.tool_executions`, `assistant.pending_actions`. Todas con `organization_id`, PK compuesta, FK compuestas a la conversación y RLS.

**`ai.model_calls`** (US-046): `organization_id`, `id`, `turn_id` NULL, `conversation_id` NULL, `purpose` (`assistant_turn` · `summary` · `evaluation`), `provider`, `model`, `attempt`, `input_tokens`, `output_tokens`, `cached_input_tokens`, `cost_micros`, `cost_currency`, `price_version_id`, `latency_ms`, `outcome` (`success` · `timeout` · `provider_error` · `rate_limited` · `budget_denied` · `cancelled`), `input_summary` text NULL (DP; retención de US-021), `created_at`. Nunca claves del proveedor.

### 9.3 Consumo y límites de gasto (DEC-0006, ADR-0003 regla 12, US-044, SEC-023)

La plataforma paga WhatsApp (DEC-0006) y la IA. Los límites se aplican fuera del modelo, con reserva previa y bloqueo de fila.

**`usage.spend_limits`**: `organization_id`, `id`, `meter` (`ai` · `wa_service` · `wa_utility` · `wa_marketing` · `wa_authentication`), `period_kind` (`day` · `month`), `limit_micros`, `currency`, `warn_at_percent` smallint[] (p. ej. `{50,80}`; sin FK, no hace falta), `hard` boolean (al 100 %: bloquear o solo avisar), `updated_by` (`platform_ops` · `member`), `updated_at`. `UNIQUE (organization_id, meter, period_kind)`. Los cambios los hace la plataforma con funciones de operación (C13); si más adelante el propietario del negocio puede **bajar** sus propios topes, se suma esa vía sin cambiar la tabla.

**`usage.spend_counters`**: `organization_id`, `meter`, `period_kind`, `period_start` (date local de la organización), `reserved_micros`, `committed_micros`, `currency`, `updated_at`. PK `(organization_id, meter, period_kind, period_start)`.

**Falla cerrada (SEC-028, punto 1; C20):**

- Sin una fila de `spend_limits` para un medidor y período, rige el límite por defecto de plataforma `platform_controls.default_org_limits` (un valor por medidor y período), **duro**. Nunca "sin límite". Una organización creada por US-030 (A3) arranca así sin necesidad de insertar filas.
- Sin `default_org_limits` configurado para el medidor, o sin `daily_cap_platform_micros`, el asistente **no arranca** en ese entorno (verificación al iniciar el worker y en el paso 1 del turno) y no se envían mensajes que consumen ese medidor.
- Sin precio vigente en `ai_price_versions` (modelo y tipo de token) o en `messaging_price_versions` (categoría), no se llama al modelo ni se envía: `BUDGET_EXCEEDED` con alerta de operación. Un costo estimado de 0 por falta de precio nunca pasa.
- El costo estimado se **redondea hacia arriba** a micros enteros (condición de seguridad sobre A2).
- Los valores provisorios de `default_org_limits` y `daily_cap_platform_micros` para el piloto los define el propietario (**Q-SEC-5, pendiente**); se ajustan con US-007.

Protocolo de reserva (mismo para IA y WhatsApp):

1. En la transacción que crea el `outbound_message` o antes de cada llamada al modelo: `SELECT ... FOR UPDATE` del contador del período (día y mes), y del límite (o del límite por defecto de plataforma si no hay fila). También se reserva contra el contador diario de plataforma (`usage` no tiene tenant para eso: ver nota debajo).
2. Si `committed + reserved + estimado_peor_caso > limit` y el límite es duro → se rechaza (`BUDGET_EXCEEDED`). Para WhatsApp, el peor caso usa la categoría vigente de la plantilla y `unknown` = marketing (SEC-023, punto 1). Para IA, `max_output_tokens` y tokens de entrada medidos.
3. Si pasa: `reserved += estimado` y se crea el `usage_record` en `reserved`.
4. Al conocer el costo real (respuesta del modelo o webhook de estado): `reserved -= estimado`, `committed += real`, `usage_record` a `committed`. Si el envío falla sin costo: `released`.
5. Al cruzar un umbral de aviso, se encola una notificación al propietario, una sola vez por umbral y período (`singletonKey` con organización, medidor, período y umbral).

Con N envíos simultáneos y tope N−1, el bloqueo de fila serializa la reserva y se crean exactamente N−1 (US-044, criterio 4).

6. **Reservas huérfanas (SEC-028, punto 4):** un job periódico libera los `usage_records` en `reserved` más viejos que el timeout máximo de la operación más un margen (p. ej. turno 60 s + 5 min; envío: hasta que el estado del mensaje sea definitivo o venza `unknown_after_timeout`), descuenta `reserved_micros` y alerta. Corre como `app_runtime` en el contexto de cada organización: (a) en forma perezosa, dentro del paso 1 del protocolo, antes de evaluar el límite (ya tiene la fila bloqueada); y (b) con un job recurrente por organización, programado al crearla (payload generado por el sistema), para que el panel no muestre presupuesto retenido sin tráfico. No requiere privilegios de operación.
7. **Interruptores al enviar (SEC-028, punto 5):** el worker de envío verifica `assistant_global_suspend`, `outbound_automation_global_suspend`, `marketing_global_suspend` y `outbound_automation_suspended` de la organización **en la misma transacción que toma el mensaje** (`queued → sending`). Si alguno corta, el mensaje queda `failed` con `last_error_code = 'suspended'` y se libera la reserva. Los mensajes de origen `member` (bandeja humana) no se cortan con el interruptor de automatizaciones.

**Tope diario de plataforma:** se lleva en `platform.platform_spend_counters` (`meter`, `period_start`, `reserved_micros`, `committed_micros`, `currency`; sin tenant, en la allowlist, sin datos de organizaciones). `app_runtime` no tiene privilegios directos: reserva y liquida con dos funciones `SECURITY DEFINER` de `app_ops_owner` (`platform.reserve_platform_spend`, `platform.settle_platform_spend`) que solo reciben medidor e importes y devuelven `ok` o `exceeded`. Al exceder, se activa la pausa de envíos automáticos de todas las organizaciones y se alerta.

**`usage.usage_records`** (solo inserción y cambio de estado): `organization_id`, `id`, `meter`, `source_type` (`model_call` · `outbound_message`), `source_id`, `quantity`, `estimated_cost_micros`, `actual_cost_micros` NULL, `currency`, `price_version_id`, `status` (`reserved` · `committed` · `released`), `occurred_at`. Es la base de US-153, de los paneles de costo (US-141) y de la conciliación con la factura de Meta.

**Monedas de los costos [Hecho, ADR-0003]:** en la etapa 1, cada WABA del piloto se crea en ARS, y los proveedores de IA cobran en USD. Cada registro y cada límite llevan su moneda; no hay conversión automática en la fase 1. Los límites se expresan por medidor en la moneda en que se paga ese medidor.

**Referencias de precio (sin tenant):** `platform.messaging_price_versions` (ADR-0003) y `platform.ai_price_versions` (`provider`, `model`, `token_kind`, `currency`, `micros_per_million_tokens`, `valid_from`, `source`). Solo lectura para `app_runtime`.

### 9.4 Controles de plataforma

**`platform.platform_controls`** (sin tenant, allowlist): `key` PK (`assistant_global_suspend` · `outbound_automation_global_suspend` · `marketing_global_suspend` · `daily_cap_platform_micros` · `default_org_limits` · `org_ceilings`), `value` jsonb (validado por esquema por clave), `updated_at`, `updated_by_ops_event_id`. `app_runtime` solo `SELECT`. Se escribe con funciones `SECURITY DEFINER` invocables solo por `app_platform_ops` (C13), que registran `platform.ops_events`. `org_ceilings` guarda los techos de plataforma de los parámetros de la organización que afectan costo (SEC-028, punto 3).

**`platform.ops_events`** (sin tenant, allowlist; `app_runtime` sin privilegios): `id`, `occurred_at`, `operator` (identificador de la persona de la plataforma), `operation`, `organization_id` NULL, `ticket`, `reason` NOT NULL, `details` jsonb sin DP. Lo escriben solo las funciones de operación. Cuando la operación afecta a una organización, la función también inserta un evento en `audit.events` de esa organización (el propietario del negocio lo ve).

### 9.5 Funciones de operación con `FORCE RLS` (SEC-026, C18)

**Problema [Hecho, PostgreSQL 18]:** con RLS habilitada y forzada, todo acceso tiene que estar permitido por una política; `FORCE` somete también al dueño; las políticas aplican a los roles nombrados en `TO`, con herencia de membresía. Una función `SECURITY DEFINER` de `app_ops_owner` corre como ese rol, y si todas las políticas son `TO app_runtime`, no ve ni escribe filas de tenant. Los "arreglos" fáciles (darle `BYPASSRLS`, hacerlo miembro de `app_runtime`, crear la función con el administrador del servicio) convierten cada función en una puerta a todas las organizaciones. Están **prohibidos**, y CAT-07 los detecta (§13.1).

**Patrón obligatorio para toda función de operación que toque una tabla de tenant:**

```sql
-- Política específica, solo en las tablas que la función necesita y solo para los comandos que usa.
CREATE POLICY ops_tenant ON usage.spend_limits
  AS PERMISSIVE FOR ALL TO app_ops_owner
  USING      (organization_id = platform.current_organization_id())
  WITH CHECK (organization_id = platform.current_organization_id());

CREATE FUNCTION platform.set_spend_limit(
  p_organization_id uuid, p_meter text, p_period_kind text, p_limit_micros bigint,
  p_operator text, p_ticket text, p_reason text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, platform, pg_temp
AS $$
BEGIN
  -- Primera sentencia: fijar el contexto de la organización afectada (local a la transacción).
  PERFORM set_config('app.organization_id', p_organization_id::text, true);
  -- ... validaciones y escritura bajo la política ops_tenant ...
  -- En la misma transacción: platform.ops_events y audit.events de esa organización.
END $$;

REVOKE ALL ON FUNCTION platform.set_spend_limit(...) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION platform.set_spend_limit(...) TO app_platform_ops;  -- nunca a app_runtime
```

Reglas:

1. La política `TO app_ops_owner` existe solo en las tablas y comandos de la lista versionada de políticas no `TO app_runtime` (§12.6). Usa la misma condición de organización que la de tenant: la función nunca ve más de una organización por invocación.
2. `set_config(..., true)` como **primera sentencia**. La función se invoca desde la CLI de operación en una transacción propia (el valor queda solo para esa transacción).
3. Escribe `platform.ops_events` y el `audit.events` de esa organización en la misma transacción.
4. `app_runtime` no tiene `EXECUTE` sobre funciones de operación de plataforma. Las únicas funciones de `app_ops_owner` invocables por `app_runtime` son las acotadas que figuran en §12.6 (tope de plataforma, suspensiones por miembro y por presupuesto, cupo de altas, anonimización de acciones pendientes), y no reciben `organization_id` como parámetro: usan el contexto de la transacción que las invoca, así que no permiten actuar sobre otra organización.
5. Ninguna operación usa `app_migrator` ni el usuario administrador del servicio (SEC-018; SEC-026, punto 5).

Tablas con política `TO app_ops_owner` (inicial, §12.6): `identity.organizations` (`SELECT` y `UPDATE` solo de `is_internal_pilot` y `status`, con privilegio por columna), `usage.spend_limits` (`SELECT`, `INSERT`, `UPDATE`), `assistant.assistant_settings` (`SELECT` y `UPDATE` de `status`, `suspended_by`, `suspended_reason`, `suspended_at`), `audit.events` (`INSERT`). El job de cambio de período que levanta suspensiones por presupuesto invoca una función de operación acotada a `suspended_by = 'budget'`, con el mismo patrón.

---

## 10. Auditoría (`audit`) y conocimiento (`knowledge`)

**`audit.events`** (US-034)

| Columna | Tipo | Notas |
| :- | :- | :- |
| `organization_id`, `id` | PK compuesta | `id` uuidv7, ordenable por tiempo |
| `occurred_at` | timestamptz NOT NULL | |
| `actor_type` | text NOT NULL | `member` · `assistant` · `system` · `platform_ops` |
| `actor_membership_id` | uuid NULL | |
| `on_behalf_of` | text NULL | `customer` cuando el asistente actúa por un cliente |
| `customer_id` | uuid NULL | Referencia, sin copiar DP |
| `action` | text NOT NULL | Catálogo versionado en código (`booking.created`, `conversation.taken`, `autonomy.changed`, `pending_action.approved`, ...) |
| `object_type`, `object_id` | text, uuid | |
| `branch_id` | uuid NULL | Para filtrar por alcance |
| `result` | text NOT NULL | `success` · `failure` · `denied` |
| `autonomy_level` | text NULL | Acciones del asistente |
| `tool_execution_id`, `pending_action_id` | uuid NULL | Enlace al detalle |
| `request_id` | text NULL | Correlación con logs y trazas |
| `changes` | jsonb NULL | Valores anteriores y nuevos **solo de campos no sensibles**, con allowlist por tipo de objeto. Nunca contraseñas, tokens, códigos, cookies ni contenido de mensajes |

- Inmutable desde la aplicación (US-034, criterio 6): `app_runtime` tiene solo `INSERT` y `SELECT`; las políticas RLS son `FOR SELECT` y `FOR INSERT` (no hay políticas de `UPDATE` ni `DELETE`, así que fallan aunque alguien otorgue el privilegio).
- La auditoría se inserta en la **misma transacción** que la acción, salvo los intentos rechazados por permiso o por validación, que se auditan en una transacción propia (así un rechazo deja rastro aunque la acción se revierta).
- Eventos de cuenta sin organización: `auth.security_events` (ADR-0005), con email en HMAC (SEC-017).
- Volumen: se particionará por mes cuando haga falta (no en el piloto). La retención la fija US-021.

**`knowledge.entries`** (US-080, US-081): `organization_id`, `id`, `entry_key` (identificador estable de la entrada a lo largo de sus revisiones), `branch_id` NULL (nula = toda la organización; una entrada con sucursal prevalece sobre la de la organización para esa sucursal), `kind` (`location` · `policy` · `faq` · `service_info` · `general`), `title`, `body` (puede contener texto pegado de terceros: no confiable), `is_placeholder` boolean, `valid_from` timestamptz, `valid_to` timestamptz NULL, `author_membership_id`.

- Cada edición cierra la revisión vigente (`valid_to = now()`) e inserta otra. Así se cumple "el cambio rige desde la próxima conversación" (US-080, criterio 1): la conversación guarda `knowledge_as_of` al abrirse y lee las revisiones vigentes a ese instante. También da el "valor anterior" para auditoría.
- `UNIQUE (organization_id, entry_key) WHERE valid_to IS NULL`.
- Los horarios **no** se cargan acá: el conocimiento los lee de `scheduling.weekly_hours`, `date_exceptions` y la política de feriados. Una sola fuente de verdad (US-080, consideración).
- Campo vacío o `is_placeholder` = "no sé" para el asistente (US-081).

Por eso `conversations.conversations` suma la columna `knowledge_as_of timestamptz NOT NULL DEFAULT now()`.

---

## 11. Pedidos y tareas (esbozo para M3)

Solo lo necesario para comprobar que el núcleo los admite sin rediseño. Se detallan en sus historias.

- **`orders.catalog_items`**: `organization_id`, `id`, `branch_id` NULL, `name`, `price_minor`, `currency`, `status`, `is_placeholder`.
- **`orders.orders`**: `organization_id`, `id`, `code`, `branch_id`, `customer_id`, `source_conversation_id`, `fulfillment` (`pickup` · `delivery`), `status` (`draft` · `placed` · `confirmed` · `preparing` · `ready` · `out_for_delivery` · `delivered` · `picked_up` · `cancelled`), `subtotal_minor`, `fees_minor`, `total_minor`, `currency`, `payment_status` (`unpaid` · `paid_manual`, sin pagos online, P3), `delivery_address` (DP), `creation_key`, `version`.
- **`orders.order_items`** (tabla hija): `organization_id`, `id`, `order_id` (FK compuesta), `catalog_item_id` (FK compuesta), `name_snapshot`, `unit_price_minor_snapshot`, `quantity`, `line_total_minor`. Tiene `organization_id` propio y RLS: es exactamente el caso de "tabla hija" de SEC-005.
- Totales: los calcula un servicio determinista (US-112). **[Propuesta]** Un `CHECK` en `orders` que verifique `total_minor = subtotal_minor + fees_minor`, y una prueba que recalcula el subtotal desde los ítems.
- **`tasks.tasks`**: `organization_id`, `id`, `branch_id` NULL, `department_id` NULL, `title`, `description` (DP posible), `assignee_type` (`member` · `assistant`), `assignee_membership_id` NULL, `due_at`, `status` (`open` · `in_progress` · `done` · `cancelled`), `source_conversation_id` NULL, `created_by_actor`.

Los pedidos reutilizan cliente, conversación, auditoría, idempotencia, herramientas y medición sin cambios en el núcleo.

---

## 12. RLS, roles y allowlist (C2)

### 12.1 Roles de base

| Rol | Login | Bypass | Privilegios |
| :- | :- | :- | :- |
| `app_migrator` | Sí (solo despliegue) | No | Dueño de esquemas y tablas. Nunca se usa en runtime ni en operación (SEC-018) |
| `app_runtime` | Sí | No | DML según tabla (abajo). No es dueño de nada. Sin acceso a `auth` ni a `platform.channel_routes` |
| `app_auth` | Sí | No | DML solo sobre `auth` (ADR-0005) |
| `app_routing_owner` | No | No | Dueño de las funciones de ruteo; `SELECT`/`INSERT`/`UPDATE` sobre `platform.channel_routes` (C3); `SELECT` sobre `channels.onboarding_sessions` con la política `FOR SELECT TO app_routing_owner` de §12.6 (SEC-030) |
| `app_platform_ops` | Sí (CLI de operación) | No | Solo `EXECUTE` sobre funciones de operación (C13). Sin privilegios directos sobre tablas, sin políticas y sin pertenencia a otros roles (SEC-026, punto 4) |
| `app_ops_owner` | No | No | **[Propuesta, A5]** Dueño de las funciones de operación. Privilegios mínimos por tabla y columna, y políticas `TO app_ops_owner` solo en las tablas de §12.6. Nunca `BYPASSRLS` (§9.5) |

**Reglas de roles (C18, verificadas por CAT-07):**

- Ningún rol de la aplicación (`app_migrator`, `app_runtime`, `app_auth`, `app_platform_ops`, `app_routing_owner`, `app_ops_owner`), sea de login o `NOLOGIN`, tiene `rolsuper` ni `rolbypassrls`.
- Ningún rol de la aplicación es miembro de otro rol de la aplicación (`pg_auth_members`), salvo las entradas de una lista explícita versionada, **vacía en el diseño inicial**.
- Ninguna operación ni función se crea o ejecuta con el usuario administrador del servicio administrado; el único creador de objetos es `app_migrator`, en despliegue.

### 12.2 Funciones de contexto y plantilla de política

```sql
-- Contexto de tenant. Falla cerrada: sin valor -> NULL -> ninguna fila coincide.
-- Un valor que no es uuid produce error (también falla cerrada).
CREATE FUNCTION platform.current_organization_id() RETURNS uuid
  LANGUAGE sql STABLE PARALLEL SAFE
  AS $$ SELECT nullif(current_setting('app.organization_id', true), '')::uuid $$;

CREATE FUNCTION platform.current_user_id() RETURNS uuid
  LANGUAGE sql STABLE PARALLEL SAFE
  AS $$ SELECT nullif(current_setting('app.user_id', true), '')::uuid $$;

-- Plantilla para toda tabla de tenant (incluidas las hijas):
ALTER TABLE <schema>.<table> ENABLE ROW LEVEL SECURITY;
ALTER TABLE <schema>.<table> FORCE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON <schema>.<table>
  AS PERMISSIVE FOR ALL TO app_runtime
  USING      (organization_id = platform.current_organization_id())
  WITH CHECK (organization_id = platform.current_organization_id());
```

- `platform/db` setea `app.organization_id` y, cuando hay usuario, `app.user_id` con `set_config(..., true)` y parámetros, nunca interpolados (SEC-005, puntos 5, 7 y 8; SEC-019, punto 4).
- La política se declara `TO app_runtime`. Los demás roles no tienen privilegios sobre tablas de tenant y, con `FORCE`, tampoco política: falla cerrada. Las únicas políticas para otros roles son las de la lista versionada de §12.6.
- Las funciones se crean en el esquema `platform`, sin `SECURITY DEFINER`.

### 12.3 Matriz por tabla

`T` = política `tenant_isolation` de la plantilla (`USING` y `WITH CHECK`). Toda tabla de esta lista tiene `ENABLE` y `FORCE`.

| Tabla | Política | Privilegios de `app_runtime` | Notas |
| :- | :- | :- | :- |
| `identity.organizations` | `USING/WITH CHECK (id = current_organization_id())` + `FOR SELECT` por membresía activa del `app.user_id` + `ops_tenant` (§12.6) | `SELECT`, `INSERT`, `UPDATE` (sin `INSERT` ni `UPDATE` de `is_internal_pilot`, SEC-034) | Excepción documentada (SEC-019) |
| `identity.companies`, `brands`, `branches`, `departments` | T | `SELECT`, `INSERT`, `UPDATE` | Sin `DELETE` |
| `identity.memberships` | T + `FOR SELECT USING (user_id = current_user_id() AND status = 'active' AND revoked_at IS NULL)` | `SELECT`, `INSERT`, `UPDATE` | Excepción documentada (SEC-019; `revoked_at IS NULL` por SEC-019 punto 3 y SEC-038 punto 4). Las consultas de `identity` filtran también por `organization_id` explícito |
| `identity.membership_scopes` | T | `SELECT`, `INSERT`, `DELETE` | |
| `identity.invitations` | T | `SELECT`, `INSERT`, `UPDATE` | Contexto desde la URL en la aceptación (excepción SEC-020, §12.5) |
| `audit.events` | `FOR SELECT` y `FOR INSERT` con la condición de T + `FOR INSERT TO app_ops_owner` (§12.6) | `SELECT`, `INSERT` | Inmutable |
| `channels.channel_accounts`, `whatsapp_connections`, `inbound_events`, `outbound_messages`, `message_templates`, `marketing_authorizations` | T | `SELECT`, `INSERT`, `UPDATE`; `DELETE` solo en `inbound_events` (purga por retención) | |
| `channels.onboarding_sessions` | T + `FOR SELECT TO app_routing_owner` (§12.6) | `SELECT`, `INSERT`, `UPDATE` | SEC-030 |
| `channels.whatsapp_credentials` | T | `SELECT`, `INSERT`, `UPDATE` | Solo la lee la función de descifrado de `channels` (lint). Fuera de toda vista (SEC-034) |
| `customers.customers`, `customer_identities`, `privacy_notices` | T | `SELECT`, `INSERT`, `UPDATE`; `DELETE` en `customer_identities` (anonimización) | |
| `customers.consent_records` | `FOR SELECT` y `FOR INSERT` | `SELECT`, `INSERT` | Solo inserción |
| `conversations.conversations`, `handoffs`, `conversation_notes` | T | `SELECT`, `INSERT`, `UPDATE` | |
| `conversations.messages` | T | `SELECT`, `INSERT`, `UPDATE` (solo `body`, `redacted_at` y `media_ref`, privilegio por columna) | |
| `assistant.autonomy_settings`, `turns`, `tool_executions`, `ai.model_calls` | T | `SELECT`, `INSERT`, `UPDATE` | `UPDATE` de `model_calls` solo en `input_summary` (anonimización) |
| `assistant.assistant_settings` | T + `ops_tenant` (§12.6) | `SELECT`, `INSERT`, `UPDATE` **sin** `status`, `suspended_by`, `suspended_reason`, `suspended_at` (privilegio por columna) | Suspensiones solo por las funciones de §9.1 y §12.6; trigger como segunda capa (SEC-028) |
| `assistant.pending_actions` | T | `SELECT`, `INSERT`; `UPDATE` **solo** de `status`, `decided_by_membership_id`, `decided_at`, `decision_reason`, `result`, `error_code`, `execution_id`, `version` y de los campos de texto libre para anonimizar (vía función de anonimización) | Inmutables para `app_runtime`: `input`, `input_hash`, `tool_name`, `tool_version`, `preview`, `target_type`, `target_id`, `customer_id`, `conversation_id` (SEC-031). Ver nota de anonimización debajo |
| `usage.spend_limits` | T + `ops_tenant` (§12.6) | `SELECT` | Escritura solo por funciones de operación |
| `usage.spend_counters`, `usage_records` | T | `SELECT`, `INSERT`, `UPDATE` | |
| `scheduling.*`, `knowledge.entries` | T | `SELECT`, `INSERT`, `UPDATE`; `DELETE` en `weekly_hours`, `date_exceptions`, `service_requirements`, `service_eligible_resources` | |
| `orders.*`, `tasks.*` (M3) | T | A definir en M3 | Mismo patrón |

**Nota de anonimización de `pending_actions` (SEC-031 + SEC-037):** como `app_runtime` no puede modificar `input` ni `preview`, la anonimización usa la función `assistant.redact_pending_actions(p_customer_id uuid)` (`SECURITY DEFINER`, dueño `app_ops_owner`, invocable por `app_runtime`, sin parámetro de organización: usa el contexto de la transacción). Primero pasa a `cancelled` las acciones `pending` de ese cliente y después anula los campos de texto libre de `input` y `preview` **solo en filas terminales**. Así nunca se altera una acción que todavía se puede aprobar.

Vistas (todas con `WITH (security_invoker = true)`): `identity.my_organizations`, `customers.current_consents`, las vistas de bandeja de `conversations` y las vistas de lectura que publique cada módulo para `reporting` (ADR-0001, regla 2).

### 12.4 Allowlist de tablas sin RLS (C2)

Versionada en el repositorio (`apps/server/src/platform/db/rls-allowlist.ts` o equivalente). La prueba de catálogo falla si una tabla de un esquema de aplicación no tiene RLS habilitada y forzada y no figura acá.

Reglas de la allowlist (SEC-038, C25):

1. **Sin comodines.** Cada tabla se enumera por nombre calificado. Las tablas de `pgboss` y `auth` se enumeran a partir de las versiones de pg-boss y Better Auth que fije el primer PR (no se listan acá para no inventar nombres). Una actualización de esas dependencias que agregue o renombre tablas hace fallar CAT-11 y pasa por revisión.
2. **Privilegios declarados.** Cada entrada declara el conjunto exacto de privilegios esperados para `app_runtime` (y para los demás roles de la aplicación cuando corresponda). CAT-11 compara con `has_table_privilege`: un privilegio de más o de menos falla.

| Tabla | Motivo | Privilegios esperados de `app_runtime` |
| :- | :- | :- |
| `platform.channel_routes` | Ruteo sin tenant (C3) | Ninguno; solo funciones |
| `platform.currencies` | Referencia ISO 4217 | `SELECT` |
| `platform.holidays` | Referencia de feriados | `SELECT` |
| `platform.messaging_price_versions`, `platform.ai_price_versions` | Precios de referencia | `SELECT` |
| `platform.platform_controls` | Interruptores, límites por defecto y techos de plataforma | `SELECT` |
| `platform.platform_spend_counters` | Tope diario de plataforma (§9.3) | Ninguno; solo funciones |
| `platform.organization_creation_counters` | Límite de altas por usuario (SEC-035) | Ninguno; solo funciones |
| `platform.ops_events` | Auditoría de operaciones de plataforma | Ninguno |
| Tablas de `auth`, enumeradas una por una (`user`, `session`, `account`, `verification`, `two_factor`, `rate_limit`, `security_events`, más las que genere la versión fijada) | Identidad sin tenant (ADR-0005) | Ninguno (solo `app_auth`) |
| Tablas de `pgboss`, enumeradas una por una según la versión fijada | Cola (C8) | El DML mínimo que exija pg-boss, declarado tabla por tabla |
| Tablas del migrador de Kysely (`kysely_migration`, `kysely_migration_lock`) | Control de migraciones | Ninguno (solo `app_migrator`) |

Además, el registro de **excepciones de política** (no son tablas sin RLS): la política de lectura propia de `identity.memberships` y la de `identity.organizations` (SEC-019).

### 12.5 Orígenes válidos del contexto de tenant

SEC-005, punto 8, admite tres orígenes: sesión autenticada, ruta de canal y payload de job generado por el sistema. Este modelo suma dos **excepciones documentadas [Propuesta, requiere revisión de `security-engineer`]**:

1. **Aceptación de invitación** (ya aprobada como excepción en SEC-020): el `organization_id` de la URL abre una transacción que solo busca la invitación por hash y, si es válida, crea la membresía.
2. **Creación de organización (US-030):** no existe todavía una organización en contexto. El servidor genera el `id` (`uuidv7`), setea `app.organization_id` con ese valor y, en esa transacción, inserta la organización, la empresa y la marca por defecto, la membresía `owner`, los `assistant_settings` y la auditoría. Ningún valor viene del cliente. El `WITH CHECK` de cada tabla se cumple porque todo lleva ese `id`.

Ambas se implementan como funciones de `platform/db` con nombre propio (`withInvitationContext`, `withNewOrganizationContext`), de modo que una regla de lint pueda limitar quién las usa. Las dos se registran en la allowlist de excepciones de C2.

Condiciones de la excepción A3 (SEC-035, C25):

1. `withNewOrganizationContext` **no recibe** un identificador de organización: lo genera adentro con `uuidv7()`. La firma no lo admite (prueba de tipos).
2. La primera sentencia de la transacción es el `INSERT` en `identity.organizations`. No hay lecturas antes. Si falla, la transacción aborta.
3. Solo inserta en organización, empresa y marca por defecto, membresía `owner`, `assistant_settings` y auditoría. El `owner` es el `user_id` de la sesión, con email verificado (C12). Ningún campo del cuerpo de la request se copia a `is_internal_pilot`, `status` ni a las suspensiones (además, `is_internal_pilot` no tiene privilegio de `INSERT`).
4. Límite de altas por usuario y período (**[Propuesta]** 3 por día), con alerta al superarlo. Como el conteo cruza organizaciones, se lleva en `platform.organization_creation_counters` (`user_id`, `day`, `count`; sin tenant, en la allowlist, `app_runtime` sin privilegios), que solo toca la función `platform.check_organization_creation_quota()` (usa `app.user_id`; devuelve `ok` o `exceeded` e incrementa en la misma transacción del alta).
5. Los límites de gasto de la organización nueva son los por defecto de plataforma (§9.3, falla cerrada).
6. Lint: cada excepción tiene un único módulo llamador (`identity/invitations` y `identity/organizations`).

### 12.6 Políticas y funciones fuera de `app_runtime` (lista versionada, SEC-026 punto 4)

Versionada en el repositorio junto con la allowlist. CAT-03 falla si existe una política cuyo rol no sea `app_runtime` y no figure acá (tabla, rol, comando), y CAT-08 falla si una función `SECURITY DEFINER` con `EXECUTE` para `app_runtime` no figura en la segunda tabla.

| Tabla | Rol | Comandos | Motivo |
| :- | :- | :- | :- |
| `identity.organizations` | `app_ops_owner` | `SELECT`, `UPDATE` | `set_internal_pilot`, suspensión de organización (C13) |
| `usage.spend_limits` | `app_ops_owner` | `SELECT`, `INSERT`, `UPDATE` | Límites por organización (C13) |
| `assistant.assistant_settings` | `app_ops_owner` | `SELECT`, `UPDATE` | Suspensiones de `platform`/`budget` (SEC-028) |
| `assistant.pending_actions` | `app_ops_owner` | `SELECT`, `UPDATE` | `redact_pending_actions` (anonimización de filas terminales) |
| `audit.events` | `app_ops_owner` | `INSERT` | Auditoría en la organización afectada |
| `channels.onboarding_sessions` | `app_routing_owner` | `SELECT` | `register_channel_route` (SEC-030) |

Todas usan `organization_id = platform.current_organization_id()` en `USING` y `WITH CHECK`.

| Función `SECURITY DEFINER` invocable por `app_runtime` | Dueño | Recibe `organization_id` | Motivo |
| :- | :- | :- | :- |
| `platform.resolve_channel_route`, `register_channel_route`, `deactivate_channel_route`, `list_active_routes` | `app_routing_owner` | No | C3, SEC-030 |
| `platform.reserve_platform_spend`, `settle_platform_spend` | `app_ops_owner` | No | Tope diario de plataforma (§9.3) |
| `platform.check_organization_creation_quota` | `app_ops_owner` | No (usa `app.user_id`) | SEC-035 |
| `assistant.apply_runtime_suspension` | `app_ops_owner` | No (contexto de la transacción) | Suspensión por miembro o por presupuesto; nunca toca `platform` (§9.1) |
| `assistant.lift_budget_suspension_on_new_period` | `app_ops_owner` | No (contexto de la transacción) | Solo `suspended_by = 'budget'` y solo si el período vigente tiene saldo |
| `assistant.redact_pending_actions` | `app_ops_owner` | No (contexto de la transacción) | SEC-031 + SEC-037 |

Las funciones de operación de plataforma (`set_internal_pilot`, `set_spend_limit`, `suspend_assistant_platform`, `lift_platform_suspension`, escritura de `platform_controls`) solo tienen `EXECUTE` para `app_platform_ops`.

---

## 13. Pruebas de aislamiento (C2, US-033)

Todas en CI, contra PostgreSQL 18 real, con el rol `app_runtime` (ADR-0001). Datos sintéticos; dos organizaciones de prueba `A` y `B` con datos en todos los módulos.

### 13.1 Pruebas de catálogo (corren desde la primera migración)

| # | Verificación | Consulta base |
| :- | :- | :- |
| CAT-01 | Toda tabla de los esquemas de aplicación tiene `relrowsecurity` y `relforcerowsecurity`, salvo la allowlist | `pg_class` + `pg_namespace`, `relkind IN ('r','p')` |
| CAT-02 | Toda política de esas tablas que cubre `ALL`, `INSERT` o `UPDATE` tiene `WITH CHECK`; las de `ALL`, `SELECT`, `UPDATE` o `DELETE` tienen `USING`; no hay políticas `TO PUBLIC` | `pg_policies` (`cmd`, `qual`, `with_check`, `roles`) |
| CAT-03 | Toda tabla con RLS tiene al menos una política para `app_runtime` (si no, es inaccesible: error de diseño, no de seguridad). **Ampliada (SEC-026):** toda política cuyo rol no sea `app_runtime` figura en la lista versionada de §12.6 con la misma tabla, rol y comando; ninguna política tiene `USING (true)` ni omite la condición de organización | `pg_policies` |
| CAT-04 | Toda tabla de tenant tiene `organization_id uuid NOT NULL` (salvo `identity.organizations`) | `information_schema.columns` |
| CAT-05 | Toda FK entre tablas de tenant incluye `organization_id` como primera columna en ambos extremos | `pg_constraint` (`contype = 'f'`, `conkey`, `confkey`) |
| CAT-06 | Toda vista y vista materializada de los esquemas de aplicación tiene `security_invoker=true` (no se permiten materializadas sin revisión) | `pg_class.reloptions` |
| CAT-07 | **Ampliada (C18, SEC-026; bloqueante en la migración 0001).** Ningún rol de la aplicación, **de login o `NOLOGIN`** (`app_migrator`, `app_runtime`, `app_auth`, `app_platform_ops`, `app_routing_owner`, `app_ops_owner`), tiene `rolsuper` ni `rolbypassrls`. Ningún rol de la aplicación es miembro de otro rol de la aplicación (en ninguna dirección), salvo la lista explícita versionada (vacía al inicio). `app_runtime` no es dueño de ninguna relación, función ni esquema. Prueba negativa: una rama con `ALTER ROLE app_ops_owner BYPASSRLS` o `GRANT app_runtime TO app_ops_owner` hace fallar CI | `pg_roles` (`rolsuper`, `rolbypassrls`), `pg_auth_members`, `pg_class.relowner`, `pg_proc.proowner` |
| CAT-08 | Funciones `SECURITY DEFINER`: `search_path` fijado en `proconfig`, dueño sin bypass y sin pertenencia a otros roles, dueño en {`app_routing_owner`, `app_ops_owner`}, sin `EXECUTE` para `PUBLIC`. Las que tienen `EXECUTE` para `app_runtime` figuran en la lista de §12.6; las de operación de plataforma solo tienen `EXECUTE` para `app_platform_ops` | `pg_proc`, `has_function_privilege` |
| CAT-09 | `app_runtime` no tiene privilegios sobre `auth.*`, `platform.channel_routes`, `platform.ops_events`, `platform.platform_spend_counters` ni `platform.organization_creation_counters`; no tiene `UPDATE`/`DELETE` sobre `audit.events` ni `consent_records`; no tiene **`INSERT` ni `UPDATE`** sobre `organizations.is_internal_pilot` (SEC-034); no tiene `UPDATE` sobre `assistant_settings.status`/`suspended_*` (SEC-028) ni sobre las columnas inmutables de `pending_actions` (SEC-031). `app_platform_ops` no tiene privilegios sobre ninguna tabla | `has_table_privilege`, `has_column_privilege` |
| CAT-10 | Ninguna tabla de aplicación concede privilegios a `PUBLIC` | `aclexplode(relacl)` |
| CAT-11 | La allowlist del repositorio coincide exactamente con las tablas sin RLS (ni de más ni de menos), **sin comodines**, y los privilegios de cada rol sobre cada tabla de la allowlist coinciden con los declarados (SEC-038) | Comparación + `has_table_privilege` |
| CAT-12 | **Nueva (SEC-038).** Toda restricción `UNIQUE`, `PRIMARY KEY` o `EXCLUDE` (e índice único) de una tabla de tenant incluye `organization_id`. Excepciones intencionales: las de `platform.channel_routes`. Prueba negativa: una tabla de prueba con `UNIQUE (code)` sin `organization_id` hace fallar CI | `pg_constraint`, `pg_index` |
| CAT-13 | **Nueva (SEC-037).** Toda columna con `COMMENT 'DP'` figura en el plan de exportación y anonimización (§6.3) | `pg_description` + comparación |

### 13.2 Pruebas de comportamiento por módulo

Cada módulo agrega su archivo de pruebas de aislamiento; una prueba de meta-nivel falla si un esquema de aplicación con tablas no tiene su archivo registrado (responde la pregunta abierta de US-033 con un control automático, no con un checklist).

| # | Escenario | Resultado esperado |
| :- | :- | :- |
| ISO-01 | Consulta a cada tabla sin `app.organization_id` | 0 filas (o error de cast) |
| ISO-02 | En contexto A, `SELECT` de cada tabla | Ninguna fila con `organization_id = B` |
| ISO-03 | En contexto A, `INSERT` con `organization_id = B` en cada tabla | Rechazo por `WITH CHECK` |
| ISO-04 | En contexto A, `UPDATE ... SET organization_id = B` | Rechazo por `WITH CHECK` |
| ISO-05 | En contexto A, `UPDATE`/`DELETE` por `id` de una fila de B | 0 filas afectadas |
| ISO-06 | En contexto A, insertar una fila que referencia un ID de B (reserva con recurso de B, asignación con reserva de B, ítem con pedido de B, conversación con cliente de B, membresía con sucursal de B) | Rechazo por FK compuesta |
| ISO-07 | Asignación de reserva a un recurso de otra sucursal de la misma organización | Rechazo por FK `(organization_id, branch_id, resource_id)` |
| ISO-08 | Prueba de pool: en la misma conexión, transacción con A y luego con B; y transacción con A seguida de una sin contexto | La segunda no ve filas de A; la tercera ve 0 filas |
| ISO-09 | Lo mismo con `app.user_id` (SEC-019) | Sin filtración de membresías entre transacciones |
| ISO-10 | Usuario con membresías en A y B, en contexto A, lista miembros de A | No aparecen filas de B |
| ISO-11 | `my_organizations` sin `app.user_id` / con membresía revocada | 0 filas / la organización revocada no aparece |
| ISO-12 | Vistas: cada vista en contexto A | Solo filas de A |
| ISO-13 | API: usuario de A con identificadores de B en cada endpoint de lectura y escritura | 403 o 404 y 0 filas de B leídas |
| ISO-14 | Job con payload de A que referencia un ID de B | El handler no encuentra la entidad (RLS) y falla sin efecto |
| ISO-15 | Lote de webhook con entradas de A y B | Un evento por entrada, cada uno en su organización (C3) |
| ISO-16 | Herramienta del asistente en contexto de A con un ID de B en la entrada | `NOT_FOUND` sin revelar existencia (US-015) |
| ISO-17 | Mismo BSUID o teléfono escribe a A y a B | Dos fichas independientes (US-070, criterio 3) |
| ISO-18 | SSE: mensaje nuevo en A | Solo lo reciben sesiones de A con alcance sobre la sucursal (SEC-010) |
| ISO-19 | Empleado con `scope_mode = 'branches'` y cero sucursales | No ve conversaciones, reservas ni recursos de ninguna sucursal |
| ISO-20 | Exclusión de reservas: N transacciones concurrentes sobre el mismo recurso y franja (y profesional + box compartido) | Exactamente 1 reserva (US-095) |
| ISO-21 | Cada función de operación invocada con la organización A (SEC-026) | Modifica solo A; deja un `ops_events` y un `audit.events` en A. Invocada por `app_runtime`: error de permisos |
| ISO-22 | Conciliación con rutas de A y B y la conexión de B desactivada (SEC-026) | Detecta la diferencia en B; la transacción de B no lee filas de A |
| ISO-23 | En contexto A, `deactivate_channel_route` con el `phone_number_id` de B (SEC-030) | `not_found`; la ruta de B sigue activa |
| ISO-24 | `register_channel_route` sin sesión consumida en la transacción, con sesión de otra organización o con sesión `rejected_*` (SEC-030) | Error; sin ruta |
| ISO-25 | Webhook firmado de un contacto `assistant_excluded` (mensaje y eco) (SEC-029) | 0 filas en `messages`, 0 jobs de turno, `excluded_message_count` incrementado, `payload_ciphertext` nulo |
| ISO-26 | Empleado lista la bandeja con conversaciones `business_phone` sin intervención del asistente y de contactos `pending_review` (SEC-029) | No las ve; `owner`/`admin` sí |
| ISO-27 | Marcar o desmarcar `assistant_excluded` con rol `employee` / `owner` (SEC-029) | 403 / éxito con evento de auditoría |
| ISO-28 | Organización nueva sin filas de `spend_limits`; con límite por defecto agotado; modelo sin precio (SEC-028) | Aplica el límite por defecto; `BUDGET_EXCEEDED`; sin llamada al modelo |
| ISO-29 | `PATCH` de configuración con `max_auto_replies_per_contact_hour` sobre el techo; levantar suspensión `platform` o `budget` desde el panel (SEC-028) | 422; 403 |
| ISO-30 | Reserva de costo sin liquidar más allá del plazo; interruptor global activado después de encolar (SEC-028) | Se libera con alerta; el worker no envía |
| ISO-31 | Alta de organización con `is_internal_pilot: true` en el cuerpo; 4 altas seguidas del mismo usuario (SEC-034, SEC-035) | Queda en `false`; la cuarta se rechaza |
| ISO-32 | Texto cifrado de token copiado entre dos filas de prueba; escaneo de respuestas de la API (SEC-034) | No descifra; ninguna respuesta contiene `token_ciphertext` |
| ISO-33 | `user_changed_user_id` con `previous_user_id` de otra organización u otro portfolio; BSUID nuevo con el teléfono de una ficha existente; webhook con `parent_user_id` (SEC-036) | Ficha nueva sin asociación; ficha nueva; el campo no se persiste |
| ISO-34 | Anonimización de un cliente sintético con mensajes, derivación, nota, acción pendiente y reserva con nota (SEC-037) | 0 valores no nulos en las columnas (DP) que le pertenecen |

---

## 14. Migraciones y reversión

Orden propuesto de migraciones (todas en SQL explícito con el migrador de Kysely, ADR-0001):

| # | Contenido | Hito |
| :- | :- | :- |
| 0001 | Roles, extensiones (`btree_gist`), esquemas, `platform.current_*`, `platform.currencies`, pruebas de catálogo C2 activas, **incluidas CAT-07 ampliada (C18, bloqueante), CAT-11 sin comodines con privilegios declarados y CAT-12** | M1, antes de cualquier tabla de negocio |
| 0002 | `auth` (SQL generado por la CLI de Better Auth, versionado) | M1 |
| 0003 | `identity` (organizaciones, jerarquía, membresías, alcances, invitaciones) y `audit.events`; `REVOKE INSERT, UPDATE (is_internal_pilot)` (C25) | M1 |
| 0004 | `platform.channel_routes` y funciones (C3, SEC-030); `channels`, incluida `whatsapp_credentials` (C25). Como `register_channel_route` lee una tabla de tenant (`onboarding_sessions`), le aplica la misma condición bloqueante de C18 que a la 0006 (ISO-23, ISO-24) | M1 |
| 0005 | `customers` (mínimo: ficha e identidades) y `conversations` | M1 |
| 0006 | `assistant`, `ai`, `usage`, `platform.platform_controls`, `platform.platform_spend_counters`, `platform.organization_creation_counters`, `platform.ops_events`, funciones de operación (C13) con el patrón de §9.5 y políticas de §12.6. **Bloqueante (C18):** no se mergea sin ISO-21 e ISO-22 y la reverificación de `security-engineer`; lo mismo vale para cualquier otra función `SECURITY DEFINER` que lea o escriba tablas de tenant | M1 |
| 0007 | `scheduling`, `platform.holidays`, `knowledge`, `customers` (aviso y consentimiento) | M2 |
| 0008+ | `orders`, `tasks`, `automations` | M3 |

- **Reversión:** mientras no haya datos reales (hasta M4, ADR-0004), cada migración tiene `down` que elimina lo que crea. CI verifica `down` → `up` de la última. Después de M4, cambios destructivos solo con expand/contract (ADR-0001).
- **Compatibilidad:** todo es nuevo; no hay datos previos que migrar.
- **Datos de referencia:** `currencies` y `holidays` se cargan con migraciones de datos idempotentes (`INSERT ... ON CONFLICT DO UPDATE`).
- **Respaldo:** sin cambios respecto de ADR-0004.
- **[Supuesto, a verificar en el spike de M1]:** el servicio administrado de Render permite crear los roles `NOLOGIN` dueños de funciones y que `app_migrator` les asigne la propiedad (ya señalado en ADR-0001).

---

## 15. Preguntas para el propietario (solo las que cambian el modelo)

| # | Pregunta | Opciones | Recomendación | Qué cambia en el modelo |
| :- | :- | :- | :- | :- |
| **Q1** | En la pizzería, ¿la reserva asigna una mesa concreta, o se maneja un cupo de personas por franja horaria sin mesa asignada? | (a) Mesa concreta, asignada automáticamente (la más chica que entra) · (b) Cupo por franja · (c) Mixto | **(a)**. Reutiliza la exclusión por recurso de §8.3 y cumple "cero superposiciones" en la base. Las mesas combinadas para grupos grandes también entran (una reserva con dos asignaciones) | (b) o (c) exigen un contador de capacidad por franja con bloqueo de fila, otro mecanismo de concurrencia y otra lógica de disponibilidad |
| **Q2** | ¿La ficha de cliente es de la organización o de cada sucursal? | (a) Organización · (b) Sucursal | **(a)**. Un cliente que va a dos sucursales es la misma persona; la vista por sucursal sale de sus reservas | (b) cambia la clave de identidad, la unicidad, la exportación y el borrado |
| **Q3** | ¿El propietario o los empleados conversan con el asistente por WhatsApp en la fase 1 (por ejemplo, "¿qué reservas hay hoy?")? | (a) No: solo clientes por WhatsApp; el personal usa el panel · (b) Sí | **(a)** en el corte piloto. Agregarlo después es aditivo | (b) requiere vincular números con membresías (`identity.member_channel_identities`), verificar esa vinculación, y herramientas con permisos de personal por canal |
| **Q4** | En coexistencia, ¿aprobás la regla de §7.3: una respuesta desde el celular pausa al asistente en esa conversación por 4 horas, con cada respuesta nueva extendiendo la pausa, configurable por organización y con devolución manual desde el panel? | (a) La regla propuesta · (b) Pausa hasta devolución manual · (c) No pausar | **(a)** | Define `human_source`, `assistant_resume_at` y `coexistence_pause_minutes` |
| **Q5** | Con "crear reserva" en nivel supervisado, ¿la reserva pendiente **retiene** el lugar hasta que se apruebe o venza? | (a) Sí, retiene · (b) No, se valida recién al aprobar | **(a)**. Si no retiene, el cliente recibe "pendiente" y la aprobación puede fallar porque otro tomó el lugar | (a) usa el estado `pending_approval` con asignación activa; (b) elimina ese estado y hace que la aprobación pueda fallar por ocupación |

**Estado al 2026-12-13: Q1 a Q5 siguen pendientes del propietario.** Opinión de `security-engineer` (no es decisión): Q4 = (a) y Q5 = (a), con los topes de SEC-039 (§8.2).

### 15.1 Cambios sobre decisiones aprobadas (A1 a A5), pendientes de aprobación

| # | Cambio | Recomendación del arquitecto | Opinión de `security-engineer` | Estado |
| :- | :- | :- | :- | :- |
| A1 | `membership_scopes` + `scope_mode` en lugar de `branch_ids` (ADR-0005) | Aprobar | Mejora (falla cerrada, admite FK). Condiciones incorporadas en §4.3 | **Pendiente del propietario** |
| A2 | Costos en `cost_micros` | Aprobar | Aceptable; redondeo hacia arriba y sin precio no hay llamada (§9.3) | **Pendiente del propietario** |
| A3 | Excepción de contexto para crear organizaciones | Aprobar | Aceptable con SEC-035 (incorporado en §12.5) | **Pendiente del propietario** |
| A4 | `messaging_allowances` → `spend_limits` + `spend_counters` (ADR-0003) | Aprobar | Aceptable y mejor; falla cerrada y techos (§9.1, §9.3) | **Pendiente del propietario** |
| A5 | Rol `app_ops_owner` `NOLOGIN` | Aprobar **con el diseño corregido de §9.5 y §12.6** | Correcto en concepto; no funcionaba como estaba escrito (SEC-026). Requiere reverificación | **Pendiente del propietario y de reverificación de SEC-026** |

También requieren aprobación la empresa y la marca por defecto (§4.1).

### 15.2 Preguntas de seguridad para el propietario (Q-SEC-4 a Q-SEC-6), pendientes

| # | Pregunta | Recomendación | Qué cambia en el modelo | Estado |
| :- | :- | :- | :- | :- |
| **Q-SEC-4** | Modo de arranque en coexistencia: (a) el asistente responde a todos desde el día 1, o (b) período inicial (p. ej. 7 días) en que no responde a contactos nuevos y el dueño los revisa en una lista "¿es cliente?" | **(b)** para los pilotos (coincide con `security-engineer`). Costo: algo de fricción en la primera semana y una pantalla simple de revisión | Nada estructural: `coexistence_onboarding_until` y `customers.review_status` ya admiten ambas (§7.3, punto 11) | **Pendiente del propietario** |
| **Q-SEC-5** | Topes provisorios para el piloto mientras US-007 no esté cerrado: límite diario de IA por organización (`default_org_limits`) y tope diario de plataforma (`daily_cap_platform_micros`) | Valores conservadores, revisables a las dos semanas del piloto. **[Supuesto orientativo, depende de ADR-0002 y no es una cifra verificada]:** del orden de USD 2 a 5 por organización por día y USD 10 a 25 de plataforma por día con 2 a 3 pilotos, con avisos al 50 y 80 % | Ninguno: son valores de `platform_controls`. **Sin valor, el asistente no se habilita (falla cerrada, C20)** | **Pendiente del propietario** |
| **Q-SEC-6** | ¿Habilitar `autonomous_restricted` para `crear_reserva` en el piloto depende del resultado de US-160 (0 afirmaciones de efecto sin ejecución en ≥ 50 casos adversariales)? Mientras tanto arranca en `supervised` | **Sí** | Ninguno: es un valor de `autonomy_settings` y un criterio de habilitación (US-015 §7) | **Pendiente del propietario** |

---

## 16. Referencias

Consultadas el 2026-12-13. El contenido externo se trató como no confiable.

- PostgreSQL 18, `CREATE TABLE` (`WITHOUT OVERLAPS` sin `WHERE`; `EXCLUDE ... WHERE`): https://www.postgresql.org/docs/18/sql-createtable.html
- PostgreSQL 18, funciones UUID (`uuidv7()`): https://www.postgresql.org/docs/18/functions-uuid.html
- PostgreSQL, Row Security Policies (las verificaciones de integridad referencial no aplican RLS; `FORCE`): https://www.postgresql.org/docs/current/ddl-rowsecurity.html (citado en la revisión de ADR-0001)
- Better Auth, Database (`advanced.database.generateId: "uuid"`): https://www.better-auth.com/docs/concepts/database
- Meta, Business-scoped user IDs (BSUID por portfolio, `user_id`/`from_user_id`, teléfono ausente con nombres de usuario, `user_changed_user_id`, envío por BSUID desde julio de 2026, restricción de plantillas de autenticación): https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids
- Documentos del proyecto: ADR-0001, ADR-0003, ADR-0004, ADR-0005; `docs/security/2026-12-10-revision-adr-0001.md`; `docs/security/2026-12-10-revision-adr-0005-0003.md`; `docs/product/plan-mvp-fase-1.md`; issues #16, #17, #23 a #27, #30 a #35, #37, #39, #41, #42, #44, #46, #48, #50, #54 a #60 y #64 del repositorio.

- PostgreSQL 18, Row Security Policies (denegación por defecto, `FORCE` y el dueño, `BYPASSRLS`, políticas por rol con herencia de membresía, verificaciones de unicidad y FK que saltean RLS): https://www.postgresql.org/docs/18/ddl-rowsecurity.html (citado por `security-engineer` en la revisión del 2026-12-13; no reconsultado por el arquitecto en esta versión).
- Revisión de seguridad: `docs/security/2026-12-13-revision-us-014-015.md` (SEC-026 a SEC-039, C18 a C25).

**No verificado:** si `updateSession` de Better Auth respeta `input: false` (SEC-014, sigue abierto); que el servicio administrado de Render permita la configuración de roles dueños de funciones (ahora también: políticas `TO` roles `NOLOGIN` y `set_config` dentro de funciones `SECURITY DEFINER`, que son comportamiento estándar de PostgreSQL); el comportamiento de los ecos de coexistencia con envíos de la API (se cubre igual con la regla 8 de §7.3); fechas exactas del despliegue de nombres de usuario de WhatsApp en Argentina; los nombres de tablas de pg-boss y Better Auth de las versiones a fijar (§12.4).

---

## 17. Historial

| Fecha | Versión | Cambio | Autor |
| :- | :- | :- | :- |
| 2026-12-13 | 1 | Versión inicial (Propuesto) | software-architect |
| 2026-12-13 | 2 | Incorpora la revisión de seguridad `docs/security/2026-12-13-revision-us-014-015.md` (veredicto: Aprobado con observaciones). **SEC-026/C18:** patrón de funciones de operación con políticas `TO app_ops_owner` y contexto fijado dentro de la función (§9.5), lista versionada de políticas y funciones fuera de `app_runtime` (§12.6), reglas de roles (§12.1), CAT-03/07/08/09 ampliadas, conciliación de rutas por organización (§5.2.1), condición bloqueante en las migraciones 0001, 0004 y 0006 (§14). **SEC-034:** token en `channels.whatsapp_credentials` con AEAD y AAD; `REVOKE INSERT, UPDATE (is_internal_pilot)`. **SEC-028/C20:** falla cerrada sin límite, sin precio o sin tope de plataforma; techos de plataforma; suspensiones de `platform`/`budget` solo por funciones de operación; liberación de reservas huérfanas; interruptores verificados al enviar; tope diario de plataforma; derivación independiente del presupuesto. **SEC-029/C21:** minimización en el borde para contactos excluidos, exclusión solo por `owner`/`admin` auditada, visibilidad de conversaciones `business_phone`, modo de arranque (Q-SEC-4, pendiente). **SEC-030/C22:** `deactivate` filtrada por organización, `register` atada a la sesión de alta consumida, precisiones de C5. **SEC-031:** columnas inmutables de `pending_actions` y anonimización por función. **SEC-032:** ecos no disparan turnos; `parent_user_id` no se persiste. **SEC-035 a SEC-038:** condiciones de A3, BSUID, marca DP y CAT-13, allowlist sin comodines con privilegios declarados, CAT-12, `revoked_at` en la política de membresías. **SEC-039:** topes de reservas pendientes, resumen de derivación etiquetado. Nuevas pruebas ISO-21 a ISO-34. Q1 a Q5, A1 a A5 y Q-SEC-4 a Q-SEC-6 siguen **pendientes del propietario** (§15). Estado: Propuesto | software-architect |
