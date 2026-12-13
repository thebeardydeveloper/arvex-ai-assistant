# ADR-0001 — Stack de aplicación y forma de la solución

- **Estado:** Aceptado
- **Fecha:** 2026-12-10
- **Autor:** software-architect
- **Aprobación:** propietario, 2026-12-13, DEC-0009 (aprobado tal como está, con las recomendaciones del ADR en sus preguntas abiertas y las condiciones de seguridad vigentes)
- **Requisitos relacionados:** US-010 (hito M0). No hay `REQ-*` aprobados todavía; se apoya en `docs/product/plan-mvp-fase-1.md` §3, §6, §7 y §8 (DEC-0003).
- **Dependencias con otros ADR:** ADR-0002 (proveedor de modelos de IA), ADR-0003 (WhatsApp directo vs BSP), ADR-0004 (hosting, ubicación de datos y entornos). Ver §"Dependencias".
- **Revisión de seguridad:** [`docs/security/2026-12-10-revision-adr-0001.md`](../../security/2026-12-10-revision-adr-0001.md), veredicto "Aprobado con condiciones" (C1–C8).
- **Historial de cambios:**
  - 2026-12-10 — Versión inicial (Propuesto).
  - 2026-12-10 — Corrección por SEC-002: se reemplaza el ruteo de webhooks con funciones `SECURITY DEFINER` cuyo dueño era `app_migrator` (no funciona con `FORCE RLS`) por una tabla de ruteo de plataforma con un rol dueño dedicado, sin bypass, y resolución del tenant por cada `entry`. Se agregan referencias a las condiciones C2, C3 y C8 y el enlace a la revisión. Sigue en estado Propuesto.

> Convención: **[Hecho]** verificado en documento aprobado o fuente citada · **[Supuesto]** asumido para avanzar · **[Propuesta]** requiere aprobación · **[Pregunta]** decide el propietario.

---

## Contexto

### Qué decide este ADR

Solo: lenguaje y runtime, framework de backend y de frontend, acceso a datos y migraciones, mecanismo de cola/jobs y programador, estructura del monolito modular (módulos y límites), testing y CI.

Quedan fuera: proveedor de modelos de IA (ADR-0002), canal WhatsApp (ADR-0003), hosting y ubicación de datos (ADR-0004). Tampoco decide autenticación de usuarios del panel (ver hallazgo H-01 más abajo).

### Restricciones y requisitos que lo motivan

- **[Hecho]** Monolito modular como punto de partida, sin microservicios en fase 1; una base relacional con `organization_id` en todas las tablas de negocio y aislamiento reforzado en la base (RLS); cola de trabajos y programador para recordatorios, reintentos y webhooks; panel web responsive sin app nativa (plan §6.1, aprobado como base por P7/DEC-0003, no como decisión de stack).
- **[Hecho]** La IA interpreta y elige herramientas; las herramientas son servicios de dominio deterministas que validan permisos, disponibilidad, horarios e importes. El modelo nunca escribe en la base. Abstracción propia de proveedor de IA. Idempotencia, límite de pasos, presupuesto por organización y registro de cada llamada (plan §6.2).
- **[Hecho]** El código lo escriben agentes de Claude Code y el propietario revisa PRs (P4). El cuello de botella es la revisión. Pesan: tipado estricto, buenas herramientas de testing, código fácil de revisar y un ecosistema que los agentes manejen bien.
- **[Hecho]** El propietario tiene experiencia en React/Next.js (plan §6.3).
- **[Hecho]** i18n desde el diseño; solo se implementa es-AR, ARS y `America/Argentina/Buenos_Aires` (plan §3.2).
- **[Hecho]** Prevención de doble reserva bajo concurrencia (US-095), cálculo determinista de disponibilidad (US-091) y de totales (US-112).
- **[Hecho]** Principios de la visión: simplicidad, aislamiento de datos, independencia de proveedores, portabilidad de datos.
- **[Supuesto]** Volumen del piloto bajo: 2 negocios propios, más 1 o 2 externos (US-005). Decenas a pocos cientos de conversaciones por día en total. Impacto si es falso: ninguno relevante para esta decisión; el stack propuesto escala holgadamente más allá de eso en un solo proceso por rol.
- **[Supuesto]** No hay un equipo humano de desarrollo que imponga un lenguaje; si en el futuro se suman personas, el criterio "lenguaje más común en el mercado laboral local" podría pesar distinto.

### Necesidades técnicas concretas que el stack debe cubrir bien

1. Webhooks entrantes (WhatsApp) con verificación de firma sobre el cuerpo crudo, respuesta rápida y procesamiento asíncrono.
2. Transacciones con control de concurrencia (reservas) y RLS por organización aplicado en cada transacción.
3. Jobs programados (recordatorios, confirmaciones), reintentos con backoff, deduplicación e idempotencia.
4. Llamadas a modelos de IA con tool calling, timeouts y streaming opcional, detrás de una interfaz propia.
5. Panel web autenticado (bandeja, agenda, configuración) con actualización casi en tiempo real de la bandeja.
6. Contratos tipados entre panel y API, y entre el asistente y las herramientas (esquemas de entrada/salida validados en runtime).

---

## Alternativas consideradas

### Resumen comparativo

| Alternativa | Ventajas | Desventajas | Costo (rango) | Riesgos | Reversibilidad |
| :- | :- | :- | :- | :- | :- |
| **A. TypeScript full-stack: Node.js + Fastify (API y worker) + React/Vite (panel) + Kysely + pg-boss** | Un solo lenguaje y un solo sistema de tipos de punta a punta; esquemas Zod compartidos entre panel, API y herramientas del asistente; aprovecha la experiencia del propietario en React; ecosistema que los agentes manejan muy bien; backend explícito (sin "magia" de framework) fácil de revisar; cola sobre PostgreSQL sin infraestructura extra | Node tiene un solo hilo de CPU por proceso (irrelevante para esta carga, que es I/O); el ecosistema npm exige disciplina de dependencias (supply chain); sin el "todo incluido" de Next.js hay que armar router y data fetching del panel | Licencias: 0 (todo OSS). Infra: 1 base PostgreSQL + 2 procesos (API y worker) de la misma imagen; el monto depende de ADR-0004. Sin Redis | Supply chain npm; deriva de versiones mayores (TS 7, Fastify 6 en alpha); disciplina de límites entre módulos depende de CI | Baja para el lenguaje (cambiarlo implica reescribir). Media-alta para framework, ORM y cola, si se respetan los límites internos propuestos |
| **B. TypeScript con Next.js full-stack (App Router, route handlers, server actions) + worker Node aparte** | Máximo aprovechamiento de la experiencia del propietario; un solo framework para UI y endpoints; buen DX | Mezcla UI y lógica de servidor en el mismo árbol: la lógica de dominio tiende a filtrarse a server actions y componentes de servidor, y eso dificulta mantener límites de módulo y revisar seguridad; el worker de jobs igual necesita un proceso Node separado, así que no se ahorra un componente; superficie de ataque mayor (RSC, server actions, middleware) en un producto multi-tenant; el modelo de despliegue y caché de Next.js agrega conceptos que el panel autenticado no necesita (no hay SEO ni páginas públicas) | Igual que A en licencias e infra; ligeramente más simple de desplegar si el hosting está optimizado para Next.js (depende de ADR-0004) | Next.js publica releases de seguridad con frecuencia (p. ej. el release de seguridad programado para el 2026-08-26 que parchó 16.3 y 15.5); acoplamiento a la evolución del framework y su modelo de rendering | Media: se puede extraer un backend aparte después, pero con costo de mover lógica |
| **C. Python (FastAPI + SQLAlchemy 2 + Alembic + cola sobre Postgres o Celery) + React/Vite** | FastAPI y Pydantic son maduros y tipados; Python domina el ecosistema de IA/ML (útil si en el futuro hay evaluación o procesamiento propio de modelos); SQLAlchemy/Alembic son muy maduros | Dos lenguajes, dos toolchains, dos sets de lint/test/CI; los tipos entre panel y API se sincronizan por generación de código desde OpenAPI (un paso más que puede desincronizarse); el tipado de Python se verifica de forma estática opcional (mypy/pyright), menos estricto en la práctica que TypeScript; async en SQLAlchemy agrega complejidad; no aprovecha la experiencia declarada del propietario para revisar el backend | Licencias: 0. Infra: igual que A si la cola es sobre Postgres; si se usa Celery, se suma un broker (Redis o RabbitMQ). CI: más minutos por correr dos toolchains | Revisión más lenta para el propietario en el backend; desincronización de contratos front/back; dos superficies de dependencias (PyPI y npm) | Baja para el lenguaje del backend |
| **D. TypeScript con NestJS en lugar de Fastify "plano"** | Módulos, inyección de dependencias y estructura impuestos por el framework; muy conocido | Decoradores, DI y metadatos en runtime: más ceremonia y más indirección para revisar; mucho código de infraestructura para un equipo de un revisor | Igual que A | Acoplamiento fuerte al framework | Media |
| **E. Posponer la decisión** | Ninguna real | Bloquea M1 (US-014, US-015 y todo EP-04/EP-05 dependen de esto) | Costo de oportunidad: demora del corte piloto | — | — |

### Detalle por componente (dentro de TypeScript)

| Componente | Recomendado | Alternativas evaluadas | Motivo |
| :- | :- | :- | :- |
| Runtime | **Node.js 26 LTS** (fallback: Node 24 LTS si el hosting de ADR-0004 no ofrece 26) | Bun, Deno | Node es el runtime con mayor compatibilidad y soporte de proveedores de hosting y SDKs. Bun/Deno no aportan algo que este producto necesite y suman riesgo de compatibilidad |
| Lenguaje | **TypeScript** en modo `strict`, versión que soporte toda la cadena (ver nota) | — | Ver nota sobre TS 6 vs 7 |
| Backend HTTP | **Fastify 5.x** | Express, Hono, NestJS | Validación de esquemas y serialización integradas, hooks de ciclo de vida claros (útiles para resolver tenant y permisos por request), logger estructurado (pino) con redacción, acceso al cuerpo crudo para verificar firmas de webhooks. Express es más simple pero con menos estructura y tipado; Hono está orientado a edge, que no necesitamos |
| Frontend | **React 19 + Vite 8 (SPA)** con router y data fetching tipados (TanStack Router/Query o equivalente) | Next.js (alternativa B) | El panel es una aplicación autenticada, sin SEO; una SPA servida como estáticos es lo más simple y deja toda la lógica en la API. El propietario reutiliza su experiencia en React |
| Validación y contratos | **Zod** (esquemas compartidos en un paquete `contracts`) | Valibot, TypeBox | Un mismo esquema valida requests HTTP, entradas/salidas de herramientas del asistente y formularios del panel; se puede exportar a JSON Schema para tool calling de los modelos |
| Acceso a datos | **Kysely** (query builder tipado) + driver `pg` | Drizzle ORM, Prisma, SQL crudo | Ver "Acceso a datos y migraciones" |
| Migraciones | **Migraciones versionadas en SQL explícito** ejecutadas con el migrator de Kysely; tipos regenerados desde la base | drizzle-kit, Prisma Migrate | El SQL de políticas RLS, índices de exclusión y constraints queda visible en el PR |
| Cola y programador | **pg-boss 12.x** (sobre la misma PostgreSQL) | BullMQ + Redis, Graphile Worker, servicio de colas del cloud | Ver "Cola y jobs" |
| Base de datos | **PostgreSQL 18** (versión exacta según ADR-0004) | PostgreSQL 19 | 19.0 salió el 2026-11-19: conviene esperar a minors posteriores y a que los servicios administrados la ofrezcan. 18 tiene soporte hasta 2030-11-14 |
| Monorepo | **pnpm workspaces** | npm workspaces, Nx, Turborepo | Lo mínimo para compartir el paquete `contracts`. Nx o Turborepo no se justifican con 2 apps |
| Testing | **Vitest** (unit e integración), **PostgreSQL real** en integración (servicio de CI y `docker compose` local), **Playwright** (E2E) | Jest, Testcontainers | Ver "Testing y CI" |
| Lint y formato | ESLint + typescript-eslint con reglas de límites entre módulos, y Prettier | Biome | typescript-eslint permite reglas que requieren información de tipos (p. ej. promesas no esperadas) y reglas de límites de módulos. Biome es más rápido pero hoy no cubre ambas cosas al mismo nivel **[Supuesto: verificar en el primer PR]** |
| CI | **GitHub Actions** | — | El repositorio y el Project ya están en GitHub |

**Nota sobre TypeScript 6 vs 7.** **[Hecho]** TypeScript 7.0 (port nativo, compilación unas 8 a 12 veces más rápida según el anuncio) se publicó el 2026-07-08, y 6.0 (2026-03-23) es la última versión sobre la base de código JavaScript. La 7.1 beta anuncia una API nueva y distinta. **[Supuesto]** Herramientas que usan la API del compilador (typescript-eslint, generadores de tipos) pueden no soportar 7.x en forma completa todavía. **[Propuesta]** El primer PR fija la versión más nueva que soporte toda la cadena (lint con tipos, Vitest, generador de tipos de Kysely) y lo deja documentado. No es una decisión que el propietario necesite tomar.

---

## Decisión propuesta

**[Propuesta]** Alternativa **A: TypeScript full-stack** con:

- **Runtime:** Node.js 26 LTS (o 24 LTS según hosting).
- **Backend:** Fastify 5.x, una sola aplicación con dos procesos (entrypoints) desde la misma imagen: `api` (HTTP: panel, webhooks, chat web) y `worker` (jobs, programador, procesamiento de webhooks y turnos del asistente).
- **Frontend:** React 19 + Vite 8, SPA del panel. El widget de chat web (US-051, P1) se construye como un bundle aparte dentro de la misma app web, sin framework adicional.
- **Datos:** PostgreSQL 18 + Kysely + migraciones SQL versionadas + RLS por `organization_id`.
- **Jobs:** pg-boss 12.x sobre la misma base.
- **Contratos:** Zod compartido.
- **Testing:** Vitest + PostgreSQL real + Playwright. **CI:** GitHub Actions.
- **Repositorio:** monorepo pnpm con la estructura descripta abajo.

### Por qué A y no las otras

- **Frente a C (Python):** el factor dominante del proyecto es la velocidad y calidad de revisión del propietario (P4). Un solo lenguaje y un solo sistema de tipos reduce lo que el propietario tiene que leer y la cantidad de lugares donde un contrato puede desincronizarse. La ventaja de Python en IA no aplica en la fase 1: el producto consume modelos por API y los SDK oficiales de los proveedores principales existen para TypeScript **[Supuesto: se confirma en ADR-0002 para los proveedores que queden finalistas]**. Si más adelante hace falta procesamiento propio de ML, puede ser un componente aparte en Python sin cambiar el núcleo.
- **Frente a B (Next.js full-stack):** B no elimina componentes (el worker sigue siendo un proceso aparte) y mezcla capa de presentación con lógica de servidor en un producto donde el aislamiento entre organizaciones y los permisos son críticos. Con A, toda verificación de permisos y tenant pasa por un único punto (la API) y el panel es una SPA sin acceso a la base. La experiencia del propietario en React sigue sirviendo. Ver **[Pregunta] Q1**.
- **Frente a D (NestJS):** la estructura modular que daría NestJS se obtiene con convenciones simples más reglas de lint verificadas en CI, sin decoradores ni DI en runtime.

### Estructura del monolito modular

```
apps/
  server/                     # Fastify. Entrypoints: src/main-api.ts y src/main-worker.ts
    src/
      platform/               # infraestructura compartida, sin lógica de negocio
        db/                   # pool, transacción con contexto de tenant (RLS), Kysely
        jobs/                 # envoltorio fino sobre pg-boss: enqueue, schedule, handlers
        http/                 # plugins Fastify: auth, tenant, errores, rate limit
        observability/        # logger con redacción, métricas, trazas
        i18n/                 # mensajes ICU, formatos, zona horaria, moneda
        clock/                # reloj inyectable (pruebas de horarios)
      modules/
        identity/             # organizaciones, empresas/marcas/sucursales/departamentos, usuarios, roles, permisos
        audit/                # registro de acciones de usuarios y del asistente
        customers/            # clientes, consentimiento, exportación y borrado
        knowledge/            # información del negocio
        scheduling/           # recursos, servicios, disponibilidad, reservas y turnos
        orders/               # catálogo, pedidos, totales (M3)
        conversations/        # conversaciones, mensajes, bandeja, traspaso humano/asistente
        channels/             # adaptadores de canal (WhatsApp según ADR-0003, chat web); normalizan a un formato interno
        assistant/            # coordinación de IA: orquestador, registro de herramientas, política de autonomía, presupuestos
        ai-gateway/           # interfaz propia de proveedor de IA + adaptadores (según ADR-0002), registro de costo
        automations/          # automatizaciones predefinidas y acciones programadas (M3)
        tasks/                # tareas y delegación (M3)
        reporting/            # indicadores (lectura) (M3)
        usage/                # medición de consumo por organización (US-153)
  web/                        # React + Vite: panel y bundle del widget de chat
packages/
  contracts/                  # esquemas Zod y tipos compartidos API <-> web
```

**Reglas de límites [Propuesta], verificadas en CI con reglas de lint de límites de módulos:**

1. Cada módulo expone su API pública solo desde `modules/<x>/index.ts`. Ningún módulo importa archivos internos de otro.
2. Cada módulo es dueño de sus tablas. Otro módulo no lee ni escribe esas tablas directamente: usa la API pública del módulo dueño. Excepción acotada: `reporting` puede leer vistas SQL de solo lectura que publica cada módulo.
3. `platform/` no importa nada de `modules/`.
4. Solo `ai-gateway` importa SDKs de proveedores de IA. Solo `channels` importa clientes de proveedores de canal.
5. `assistant` no accede a la base de otros módulos. Invoca **herramientas**, cada una un adaptador delgado sobre la API pública de un módulo de dominio. Cada herramienta declara: esquema Zod de entrada y salida, permiso requerido, rol de interlocutor permitido, nivel de autonomía por defecto, si tiene efectos y su clave de idempotencia. El detalle de este contrato es US-015.
6. Los módulos de dominio no conocen `assistant` ni `ai-gateway`. Las mismas operaciones las usa el panel por HTTP y el asistente por herramienta, así que la validación determinista es una sola.
7. Comunicación entre módulos: llamadas síncronas a la API pública dentro de la misma transacción cuando hace falta atomicidad. Para efectos posteriores (enviar recordatorio, notificar al personal) se encola un job **en la misma transacción** que el cambio (patrón outbox con pg-boss). No se introduce un bus de eventos en la fase 1.

```mermaid
flowchart LR
  WA[WhatsApp / chat web] -->|webhook| API
  Panel[SPA React] -->|HTTP + contratos Zod| API
  subgraph Monolito[apps/server — misma imagen]
    API[proceso api<br/>Fastify] -->|encola| Q[(pg-boss<br/>en PostgreSQL)]
    W[proceso worker] -->|consume| Q
    W --> AS[assistant]
    AS --> GW[ai-gateway]
    AS -->|herramientas| DOM[módulos de dominio]
    API --> DOM
  end
  DOM --> DB[(PostgreSQL + RLS)]
  GW --> LLM[Proveedor IA<br/>ADR-0002]
```

### Acceso a datos, aislamiento y migraciones

- **Tenant en cada transacción.** Toda operación de negocio corre dentro de una transacción abierta por `platform/db` que ejecuta `set_config('app.organization_id', <id>, true)` (equivale a `SET LOCAL`, vale solo para esa transacción). Las políticas RLS comparan `organization_id` con ese valor. Si el valor no está seteado, la política no devuelve filas (falla cerrada).
- **Roles de base [Propuesta]:** `app_migrator` (dueño del esquema, solo para migraciones), `app_runtime` (sin `BYPASSRLS`, sin ser dueño de las tablas) para API y worker, y `app_routing_owner` (`NOLOGIN`, ver abajo). Ningún rol de la aplicación es superusuario ni tiene `BYPASSRLS`. Tablas de negocio con `ENABLE` y `FORCE ROW LEVEL SECURITY`. La línea base de roles y RLS, con sus pruebas de catálogo en CI, es la **condición C2** de la revisión de seguridad (SEC-005): se cumple antes de mergear la primera migración con tablas de negocio.
- **Ruteo de canal sin contexto de tenant [Propuesta, corregida el 2026-12-10 por SEC-002; condición C3]:** la única operación que necesita cruzar organizaciones es resolver a qué organización pertenece un evento entrante de un canal (p. ej. un `phone_number_id` de WhatsApp). El diseño anterior (función `SECURITY DEFINER` cuyo dueño era `app_migrator`) no funciona: con `FORCE ROW LEVEL SECURITY` el dueño también queda sujeto a RLS, y las "correcciones" obvias (dar `BYPASSRLS`, quitar `FORCE`, usar un superusuario) amplían el bypass. Se adopta la opción a) de la revisión:
  1. **Tabla de plataforma** `platform.channel_routes` (`provider`, `waba_id`, `phone_number_id`, `organization_id`, `channel_account_id`, `status`), **sin datos personales ni tokens**, con `UNIQUE (provider, phone_number_id)` y `UNIQUE (provider, waba_id)` globales. No tiene RLS y figura en la allowlist versionada de la prueba de catálogo de C2. `app_runtime` **no tiene ningún privilegio** sobre ella.
  2. **Rol dueño dedicado** `app_routing_owner`: `NOLOGIN`, sin `BYPASSRLS`, con privilegios solo sobre `platform.channel_routes` (`SELECT`; `INSERT`/`UPDATE` para las funciones de alta y baja). `app_migrator` crea las funciones y les asigna ese dueño con `ALTER FUNCTION ... OWNER TO app_routing_owner`, para lo que necesita membresía en ese rol **[Supuesto: verificar la configuración de membresía en PostgreSQL 18 y en el servicio administrado durante el spike de M1]**.
  3. **Funciones:** `platform.resolve_channel_route(provider, phone_number_id)` es `SECURITY DEFINER`, `STABLE`, con `SET search_path = pg_catalog, platform, pg_temp` y nombres totalmente calificados. Recibe solo esos parámetros y devuelve solo `organization_id` y `channel_account_id` de una ruta activa. Las altas y bajas de rutas usan funciones `SECURITY DEFINER` análogas, invocadas solo desde el flujo de alta verificado en servidor (SEC-003, condición C5). En la **misma transacción** de la migración que las crea: `REVOKE ALL ON FUNCTION ... FROM PUBLIC` y `GRANT EXECUTE ... TO app_runtime`.
  4. **Resolución por cada `entry` del lote:** Meta puede agrupar hasta 1000 actualizaciones en un POST, y cada `entry`/`change` trae su propia cuenta. La API separa el lote y resuelve el tenant **por entrada**. Cada entrada se persiste y encola en su propia transacción con su `organization_id`. Una entrada sin ruta conocida se registra sin contenido (solo IDs y tipo), con métrica y alerta, y se descarta: nunca se asigna a un tenant por defecto. Recién cuando todas las entradas quedaron persistidas o descartadas se responde 200. Si alguna falla, se responde 5xx: Meta reintenta y la deduplicación evita duplicados.
  - **Alternativa descartada:** opción b) de la revisión (RLS en la tabla de ruteo con una política `TO app_routing_owner USING (true)` y `FORCE`). Es equivalente en seguridad, pero agrega una política especial que la prueba de catálogo tendría que tratar como excepción. Con a), la regla es más simple: la tabla no es accesible para `app_runtime` y la única vía es la función.
  - **Verificación (C3):** pruebas de catálogo en CI (ningún rol de login con `rolsuper` o `rolbypassrls`; funciones `SECURITY DEFINER` con `search_path` fijado en `proconfig`, dueño sin bypass y sin `EXECUTE` para `PUBLIC`); `app_runtime` no puede hacer `SELECT` directo sobre `platform.channel_routes`; un lote sintético con entradas de dos organizaciones genera un evento por entrada con su organización; una entrada con `phone_number_id` desconocido no genera eventos de negocio.
- **Doble control.** La aplicación también filtra por `organization_id` y verifica permisos jerárquicos (organización → empresa → marca → sucursal → departamento) en el servidor. RLS es la red de seguridad, no el único control.
- **Concurrencia de reservas.** Se resuelve en la base: constraint de exclusión sobre rangos de tiempo por recurso (`EXCLUDE USING gist`, extensión `btree_gist`) o bloqueo de fila del recurso, según defina US-014/US-095. La elección del acceso a datos tiene que permitir escribir ese SQL sin pelear con la herramienta.
- **Por qué Kysely:**
  - **[Hecho]** Kysely 0.29.9 es la versión estable marcada "Latest" en GitHub (12 de noviembre). Es un query builder tipado: el SQL que se ejecuta es predecible y se revisa fácil en un PR. La transacción con un `SET LOCAL` previo es trivial de envolver.
  - **[Hecho]** Drizzle ORM está en `1.0.0-rc.6` (2026-11-20), con cambios incompatibles en codecs y migraciones entre RC. Su modelado de políticas RLS en el esquema es atractivo, pero adoptar ahora una RC con cambios incompatibles recientes, o una línea 0.x que va a quedar atrás, agrega retrabajo probable en M1–M2. Es la alternativa preferida si 1.0 sale estable y se estabiliza antes de empezar M1.
  - **[Hecho]** Prisma ORM no ofrece RLS como funcionalidad nativa de ORM 7 (el pedido de funcionalidad prisma/prisma#12735 sigue abierto). La RLS se escribe en la línea nueva "Prisma Next" (changelog 2026-07-17), que es otro producto. Para RLS por transacción hay que usar extensiones del cliente, más indirectas.
  - Contra Kysely: no es un ORM (sin relaciones automáticas). Sigue en versiones 0.x, aunque estables y mantenidas, con 0.30 en beta. Mitigación: módulos con repositorios explícitos y SQL simple.
- **Migraciones:**
  - Archivos versionados, solo hacia adelante en producción, con SQL explícito: tablas, índices, constraints, políticas RLS y grants. Cada migración incluye su `down` cuando es reversible sin pérdida de datos.
  - Los cambios destructivos siguen el patrón expand/contract: agregar, migrar, y retirar en un release posterior.
  - CI aplica todas las migraciones sobre una base vacía, corre las pruebas y verifica `down` → `up` de la última.
  - Los tipos TypeScript de las tablas se regeneran desde la base migrada (generador de tipos para Kysely). La base es la fuente de verdad del esquema.
- **Portabilidad de datos:** al usar SQL estándar de PostgreSQL y no un formato propietario de ORM, la exportación por organización (US-072, principio de portabilidad) es una consulta filtrada por `organization_id`.

### Cola y jobs

- **[Hecho]** pg-boss 12.41.0 es la última versión publicada en GitHub (4 de diciembre). Incluye un fix de seguridad en cómo corren los comandos de migración guardados. Su README indica Node 22.12+ y PostgreSQL 13+.
- **Qué cubre:** jobs diferidos (`startAfter`), cron, reintentos con backoff, expiración, claves de deduplicación/singleton, cola de fallidos (dead letter). Al vivir en PostgreSQL, un job se puede encolar en la misma transacción que el cambio de negocio, lo que evita perder o duplicar efectos sin agregar un outbox aparte **[Supuesto: verificar en un spike de M1 que el envío transaccional con la conexión de Kysely funciona como esperamos]**.
- **Contra BullMQ + Redis:** BullMQ es excelente, pero suma un componente de infraestructura (Redis) y su costo y operación. Además pierde la atomicidad con la transacción de negocio. Se justifica si el throughput de jobs supera lo que PostgreSQL maneja con comodidad, algo que el piloto no va a acercarse.
- **Uso previsto:**
  - Procesamiento de webhooks: la API verifica la firma, separa el lote y resuelve el tenant por cada `entry` (ver "Ruteo de canal sin contexto de tenant", C3), persiste cada evento con una clave única del proveedor (deduplicación) y responde rápido; el worker procesa.
  - Turno del asistente por conversación: un job por mensaje entrante, serializado por conversación con singleton key para no procesar dos mensajes de la misma conversación en paralelo.
  - Recordatorios y confirmaciones: jobs diferidos.
  - Reintentos de envíos al canal y de llamadas al modelo, con tope.
- **Envoltorio propio fino** (`platform/jobs`): `enqueue`, `schedule`, `registerHandler`, con `organization_id` obligatorio en cada payload. El handler abre la transacción con ese tenant antes de ejecutar. El envoltorio es una abstracción mínima y justificada: centraliza el contexto de tenant y permite cambiar de motor de cola sin tocar módulos.
- **Condición C8 de la revisión de seguridad (SEC-006), a cumplir en el spike de M1:** las tablas de pg-boss no tienen RLS y son compartidas por todos los tenants. Por eso:
  - En runtime, pg-boss arranca con `migrate: false` y `createSchema: false`. El esquema de pg-boss lo crea y migra `app_migrator` en el paso de despliegue. `app_runtime` solo tiene DML mínimo sobre ese esquema y arranca sin privilegio `CREATE`.
  - Los payloads llevan solo `organization_id` e identificadores, validados con esquemas Zod estrictos: nunca texto de mensajes, datos personales, tokens ni prompts. El handler carga los datos bajo RLS. El `organization_id` del payload lo pone el código del sistema desde un contexto verificado, nunca el cliente final ni el modelo.
  - `singletonKey` y claves de deduplicación siempre prefijadas con `organization_id`.
  - Retención explícita de jobs completados y fallidos, alineada con US-021.

### Tiempo real en la bandeja

La bandeja (US-060/061) necesita ver mensajes nuevos sin recargar. **[Propuesta]** Server-Sent Events desde la API, alimentados por `LISTEN/NOTIFY` de PostgreSQL o por polling corto como primera versión. No se agregan WebSockets ni un broker. Se decide el detalle en el diseño de EP-07.

### Internacionalización

- Timestamps en `timestamptz` (UTC). Cada sucursal tiene zona horaria IANA. Los cálculos de disponibilidad se hacen en la zona de la sucursal con una librería de fechas con soporte IANA (a elegir en el primer PR, con pruebas de bordes de día y de cambios de horario aunque Argentina hoy no los aplique).
- Importes como entero en unidades menores más código ISO 4217. Nunca `float`.
- Mensajes de interfaz y del sistema con formato ICU (librería a elegir en el primer PR). Formatos con `Intl`. Locale y moneda por organización y sucursal, con es-AR y ARS como únicos valores implementados.

### Testing y CI

| Nivel | Herramienta | Qué cubre | Cuándo corre |
| :- | :- | :- | :- |
| Unit | Vitest | Reglas de dominio puras: disponibilidad, totales, política de autonomía, validación de herramientas | Cada PR |
| Integración | Vitest + PostgreSQL real con rol `app_runtime` | Repositorios, RLS, **pruebas de aislamiento entre organizaciones por módulo** (US-033), pruebas de catálogo de roles y RLS (C2), ruteo de canal por entrada (C3), arranque de pg-boss sin `CREATE` (C8), concurrencia de reservas, jobs | Cada PR |
| Contrato | Vitest + esquemas Zod | API ↔ panel, herramientas del asistente, adaptadores de canal con payloads de ejemplo sintéticos | Cada PR |
| E2E | Playwright | Flujos de reserva y derivación (US-161), luego pedidos (US-162) | PR que toque `web` o flujos críticos, y en `main` |
| Evaluación de IA | Harness propio sobre Vitest (US-160) | Set de conversaciones con resultados esperados | Al cambiar prompts, herramientas o modelo, y programado. Tiene costo por ejecución: el presupuesto depende de ADR-0002 y US-007 |

- **No se usan mocks de PostgreSQL** en pruebas de datos: RLS y constraints solo se prueban contra la base real.
- **Pipeline de CI propuesto (GitHub Actions):** instalación con lockfile congelado → typecheck → lint (incluye límites de módulos) → unit → migraciones sobre base vacía + integración → build → E2E (condicional) → auditoría de dependencias y escaneo de secretos (las herramientas concretas las propone `security-engineer`).
- **Higiene de dependencias:** lockfile versionado, versiones exactas, actualizaciones agrupadas y revisadas, sin scripts de instalación innecesarios (pnpm permite restringir scripts `postinstall`).

---

## Consecuencias

### Positivas

- Un solo lenguaje y tipos compartidos: menos superficie de revisión para el propietario y menos lugares donde un contrato se desincroniza.
- Infraestructura mínima: una base PostgreSQL y una imagen con dos procesos. Sin Redis ni broker.
- Aislamiento multi-tenant en tres capas: verificación en la aplicación, RLS que falla cerrada y pruebas de aislamiento obligatorias en CI.
- La IA queda encapsulada: el dominio no depende de ella y los proveedores son reemplazables detrás de `ai-gateway`.
- Camino de evolución claro: si un módulo necesita escalar o separarse (p. ej. `channels` o `assistant`), sus límites ya están marcados y su comunicación con el resto pasa por API pública y jobs.

### Negativas y costos

- Las convenciones de límites dependen de reglas de lint y de revisión. Un framework no las impone.
- Kysely exige escribir más SQL a mano que un ORM con relaciones. Es aceptable porque los agentes escriben el código, y el SQL explícito es justamente lo que se quiere revisar.
- PostgreSQL concentra datos, cola y notificaciones: es un único punto de falla y de carga. Aceptable para el piloto; se mitiga con backups probados (US-152) y monitoreo. Revisar si la cola compite con la carga transaccional.
- **Costos [rangos con supuestos]:**
  - Licencias de software: **0** (todo open source).
  - Infraestructura incremental por esta decisión frente a la alternativa más barata: **0**, porque no agrega componentes más allá de PostgreSQL y dos procesos. El costo absoluto de hosting lo estima ADR-0004.
  - CI: minutos de GitHub Actions proporcionales a la frecuencia de PRs. El costo depende del plan de GitHub y de si el repositorio es privado **[Pregunta para ADR-0004/coordinador; no verificado]**.
  - Esfuerzo relativo, como juicio y no como medición: C (Python + React) implicaría algo más de esfuerzo de setup y de mantenimiento de contratos que A, por la doble toolchain. B (Next.js) tendría un setup inicial similar o algo menor que A, y un costo de mantenimiento de límites mayor.

### Seguridad (para revisión de `security-engineer`)

Revisión preventiva realizada el 2026-12-10: [`docs/security/2026-12-10-revision-adr-0001.md`](../../security/2026-12-10-revision-adr-0001.md), veredicto "Aprobado con condiciones". Este ADR incorpora el diseño de C3 (ruteo de canal) y remite a C2 (línea base de roles y RLS) y C8 (pg-boss). Las demás condiciones (C1 autenticación, C4 webhooks, C5 alta de canal, C6 custodia de tokens, C7 supply chain) se cumplen en los ADR e historias que las implementan.

- Superficie npm: riesgo de supply chain. Lockfile, versiones fijas, auditoría en CI y revisión de nuevas dependencias en cada PR.
- RLS mal configurada (tabla sin política, rol con bypass, `SET` sin `LOCAL` que se filtra entre requests de un pool) es el riesgo técnico más grave. Mitigaciones: `FORCE RLS`; contexto por transacción; y las pruebas de catálogo de C2 (SEC-005), que reemplazan a la prueba original "toda tabla con `organization_id` tiene RLS". La nueva regla es inversa: toda tabla de los esquemas de aplicación tiene RLS habilitada y forzada salvo una allowlist versionada (`platform.channel_routes`, tablas de pg-boss). Además, toda política cubre `USING` y `WITH CHECK`, las vistas usan `security_invoker = true` y las referencias entre tablas usan FK compuestas `(organization_id, id)`.
- Ruteo de canal: única consulta sin contexto de tenant, encapsulada en `platform.resolve_channel_route` con dueño dedicado sin bypass (C3, SEC-002).
- Webhooks: verificar la firma sobre el cuerpo crudo antes de parsear, y deduplicar por ID del proveedor.
- Jobs: el payload lleva `organization_id` y solo identificadores, y el handler debe re-verificar que las entidades referenciadas pertenecen a esa organización (RLS lo garantiza si el contexto se setea correctamente). Configuración y payloads según C8 (SEC-006).
- El SPA nunca recibe secretos. La autenticación del panel queda pendiente (H-01).

### Operación y evolución

- Dos procesos a monitorear (api y worker). Logs estructurados con redacción de datos personales desde el primer día (US-151).
- Fastify 6 está en alpha (v6.0.0-alpha.6, 2 de noviembre). La migración de 5 a 6 cae probablemente dentro de la fase 1. Es acotada si las rutas y plugins siguen convenciones estándar.

---

## Dependencias con otros ADR

| ADR | Qué necesita de este | Qué condiciona a este |
| :- | :- | :- |
| ADR-0002 (modelos de IA) | Interfaz `ai-gateway` en TypeScript; los adaptadores usan SDK oficial o HTTP directo | Si el proveedor elegido no tiene SDK TypeScript mantenido, se usa HTTP directo; no cambia el stack |
| ADR-0003 (WhatsApp) | Adaptador en `channels` y procesamiento de webhooks vía jobs | Si se elige un BSP, cambia solo el adaptador |
| ADR-0004 (hosting) | Imagen de contenedor con dos procesos, PostgreSQL administrada con extensiones `btree_gist` (y las que defina US-014), soporte de Node 26 o 24 LTS | Versión de PostgreSQL y de Node; si el hosting no permite procesos de larga duración (solo serverless), el worker de pg-boss necesita otra estrategia: **este ADR asume que el hosting permite un proceso worker persistente** |

---

## Condiciones para revisar esta decisión

- Se suma un equipo humano con otra especialidad dominante (p. ej. Python) que pase a escribir la mayor parte del código.
- El producto necesita procesamiento propio de ML o de datos que no se resuelve por API: evaluar un servicio Python aparte, sin migrar el núcleo.
- La carga de jobs o de notificaciones degrada la base transaccional (latencias p95 de la cola o de consultas sostenidamente fuera de objetivo): evaluar Redis/BullMQ o separar la base de la cola.
- Drizzle 1.0 sale estable y se estabiliza antes de M1: reconsiderar Kysely frente a Drizzle (cambio barato antes de escribir repositorios).
- ADR-0004 elige un hosting solo serverless: replantear worker y programador.
- El propietario prefiere Next.js para el panel (Q1): se adopta como frontend que consume la API, sin lógica de dominio en server actions.

---

## Hallazgos y preguntas para el propietario

- **H-01 (brecha de alcance):** ningún ADR de M0 cubre la **autenticación de usuarios del panel** (librería propia sobre Fastify o proveedor de identidad administrado). Es un requisito de US-030/US-032 y es sensible. Recomendación: agregar un ADR corto (ADR-0005) o un anexo a este, con revisión de `security-engineer`.
- **Q1 [Pregunta]:** ¿preferís Next.js para el panel por tu experiencia, aun sabiendo que el backend seguiría en Fastify y Next.js quedaría solo como frontend? Mi recomendación es React + Vite: más simple para un panel autenticado, y tu experiencia en React se aprovecha igual.
- **Q2 [Pregunta]:** ¿tenés objeción a una cola sobre PostgreSQL (pg-boss) en lugar de Redis? Es la opción más simple y transaccional, con techo de escala más bajo, que no afecta al piloto.
- **Q3 [Pregunta]:** ¿el repositorio es privado y en qué plan de GitHub? Afecta solo el costo de CI.

---

## Referencias

Consultadas el 2026-12-10. El contenido externo se trató como no confiable. Las versiones exactas se fijan en el lockfile del primer PR y pueden haber avanzado.

- Node.js, versiones y estado (v26 "Lithium" LTS desde 2026-05-05 como primera release; v24 "Krypton" LTS; v27 en alpha): https://nodejs.org/en/about/previous-releases
- PostgreSQL, política de versiones (18.7 vigente, EOL 2030-11-14; 19.0 publicada el 2026-11-19): https://www.postgresql.org/support/versioning/
- TypeScript 7.0 (2026-07-08): https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/ · TypeScript 6.0 (2026-03-23): https://devblogs.microsoft.com/typescript/announcing-typescript-6-0/
- Fastify releases (v5.12.8 "Latest"; v6.0.0-alpha.6): https://github.com/fastify/fastify/releases
- React versiones (19.3.0, 2026-09-09): https://react.dev/versions
- Vite 8 (2026-03-12) y 8.1 (2026-06-23): https://vite.dev/blog/announcing-vite8 · https://vite.dev/blog/announcing-vite8-1
- Kysely releases (0.29.9 "Latest"; 0.30.0-beta.3): https://github.com/kysely-org/kysely/releases
- Drizzle ORM releases (v1.0.0-rc.6, 2026-11-20): https://orm.drizzle.team/docs/latest-releases
- Prisma: changelog Prisma Next con RLS (2026-07-17): https://www.prisma.io/changelog/2026-07-17 · pedido de RLS abierto: https://github.com/prisma/prisma/issues/12735
- pg-boss releases (12.41.0): https://github.com/timgit/pg-boss/releases · README (requisitos Node 22.12+, PostgreSQL 13+): https://github.com/timgit/pg-boss
- Next.js 16 y minors (16.5 según el blog oficial; no verificado contra npm): https://nextjs.org/blog/next-16 · https://nextjs.org/blog
- Vitest 4 (2025-10-22) y 4.1 (2026-03-12); el índice del blog lista "Vitest 5.0" (2026-09-03), cuyo contenido no se verificó: https://vitest.dev/blog
- Playwright release notes (línea 1.65; patch exacto no verificado en fuente oficial): https://playwright.dev/docs/release-notes
- FastAPI release notes (0.163.x, noviembre de 2026), para la alternativa C: https://fastapi.tiangolo.com/release-notes/

**No verificado (a fijar en el primer PR):** versiones exactas de Zod, pnpm, typescript-eslint, el generador de tipos para Kysely y la compatibilidad de typescript-eslint con TypeScript 7.
