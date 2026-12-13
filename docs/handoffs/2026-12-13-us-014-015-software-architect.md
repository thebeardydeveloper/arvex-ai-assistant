# Handoff — US-014 (modelo de dominio y datos) y US-015 (contrato de herramientas del asistente)

- **Agente:** software-architect
- **Fecha:** 2026-12-13
- **Solicitud / tarea:** Diseñar el modelo de dominio y datos del núcleo multi-tenant (US-014, issue #16) y el contrato de herramientas del asistente (US-015, issue #17), ambos en estado Propuesto, cubriendo las entidades que necesitan las historias del corte piloto (#22 a #65).
- **Entradas consultadas:** `CLAUDE.md`; `docs/decisions/decision-log.md` (DEC-0001 a DEC-0009); ADR-0001, ADR-0003, ADR-0004 y ADR-0005 (aceptados en DEC-0009); `docs/security/2026-12-10-revision-adr-0001.md` (SEC-001 a SEC-012, C1 a C8); `docs/security/2026-12-10-revision-adr-0005-0003.md` (SEC-013 a SEC-025, C9 a C17); `docs/product/plan-mvp-fase-1.md`; issues #16 y #17, y los cuerpos de #23, #24, #25, #26, #27, #30, #31, #32, #33, #34, #35, #37, #39, #41, #42, #44, #46, #48, #50, #54, #55, #56, #57, #58, #59, #60 y #64 (leídos por la web pública de GitHub, porque esta sesión no tiene `gh`); documentación de PostgreSQL 18, Better Auth y Meta (§Referencias de cada documento).
- **Veredicto (solo QA/Security):** no aplica.

## Resultado

- `docs/architecture/domain-model.md` define:
  - Las entidades de 11 módulos, más `platform` y `auth`, con claves, estados, transiciones y reglas.
  - Las políticas RLS por tabla, la allowlist de C2 y 31 pruebas de aislamiento (11 de catálogo y 20 de comportamiento).
  - La restricción de no superposición de reservas, las migraciones y la reversión.
  - Cinco preguntas que cambian el modelo.
- `docs/architecture/assistant-tools-contract.md` define la declaración de herramientas, el contexto inyectado por el servidor, el pipeline de ejecución, el catálogo de errores, la autonomía y las acciones supervisadas, las confirmaciones desde el resultado real, la idempotencia en dos niveles, los reintentos y los límites. Incluye cinco herramientas de ejemplo y 16 pruebas de contrato.

## Hechos

- ADR-0001, ADR-0003, ADR-0004 y ADR-0005 están aceptados (DEC-0009). Las condiciones C1 a C17 siguen vigentes por historia.
- **[Docs de PostgreSQL 18]** `WITHOUT OVERLAPS` equivale a una restricción de exclusión, pero no admite `WHERE`. `EXCLUDE ... WHERE (predicado)` sí lo admite. `uuidv7()` es nativo.
- **[Docs de Better Auth]** `advanced.database.generateId = "uuid"` existe.
- **[Meta, "Business-scoped user IDs", consultado el 2026-12-13]** WhatsApp identifica a cada usuario con un BSUID por portfolio de negocio (`user_id` / `from_user_id`). El número de teléfono puede no venir si el usuario activa los nombres de usuario. El BSUID cambia si el usuario cambia de número (`user_changed_user_id` trae `previous_user_id`). El envío por BSUID está soportado desde julio de 2026. Las plantillas de autenticación de un toque, cero toques y copia de código necesitan número. **Ningún documento del proyecto lo contemplaba:** cambia la clave de identidad del cliente (US-070).
- Los issues del corte piloto son borradores con preguntas abiertas. Este diseño las cubre sin cambiar el esquema, salvo las cinco de `domain-model.md` §15.

## Supuestos

- En la fase 1 el interlocutor del asistente es siempre un cliente final (US-041, pregunta 1). Si es falso, impacto: tabla de vinculación de números del personal y herramientas para el personal (Q3). Reversible: sí, es aditivo.
- Las conversaciones con `branch_id` nulo las ve todo el personal de la organización. Si es falso, impacto: regla de aplicación, sin cambio de esquema. Reversible: sí.
- Una conversación se cierra tras 24 h sin mensajes, y el mensaje siguiente abre otra. Si es falso, impacto: un parámetro. Reversible: sí.
- Render administrado permite crear roles `NOLOGIN` dueños de funciones (ya era un supuesto de ADR-0001). Si es falso, impacto: rediseñar C3 y C13. Se verifica en el spike de M1.
- La sintaxis de Zod 4 de los esbozos se ajusta a la versión que fije el primer PR. Si es falsa, impacto: solo sintaxis.

## Propuestas (requieren aprobación)

Decisiones principales:

1. **PK compuesta `(organization_id, id)`** en toda tabla de tenant, con FK siempre compuestas. Motivo: C2 sin índices extra; las FK no aplican RLS, así que la FK compuesta es lo que bloquea referencias cruzadas. Alternativa descartada: PK `id` más `UNIQUE (organization_id, id)`, que suma un índice por tabla.
2. **Jerarquía completa con empresa y marca por defecto ocultas.** Alternativas descartadas: enlaces nulos y árbol genérico.
3. **No superposición con `EXCLUDE USING gist (organization_id =, resource_id =, occupied &&) WHERE (is_active)`** sobre `booking_allocations`, una fila por recurso ocupado: cubre profesional y box, y también mesas combinadas. Alternativas descartadas: bloqueo de fila del recurso (depende de que todo camino de escritura lo tome) y `WITHOUT OVERLAPS` (sin `WHERE`).
4. **Regla de coexistencia:** un eco desde el celular pasa la conversación a `human`/`business_phone` con una pausa deslizante de 4 h, configurable por organización entre 15 min y 24 h. Se evalúa en forma perezosa y se puede devolver desde el panel. Se ignoran los ecos cuyo `wamid` es propio. Los contactos `assistant_excluded` nunca reciben respuestas del asistente.
5. **Cliente identificado por BSUID**, con el teléfono como atributo opcional. Alta concurrente con `ON CONFLICT`. Cambio de identificador con historial (`superseded`).
6. **Consumo y límites:** un protocolo de reserva y liquidación con bloqueo de fila, común a IA y WhatsApp (`usage.spend_limits`, `spend_counters`, `usage_records`). Reemplaza y generaliza `messaging_allowances` de ADR-0003, que remitía el detalle a US-014.
7. **Contrato de herramientas:**
   - Contexto inmutable inyectado desde el job.
   - Lista de nombres prohibidos en las entradas, verificada en CI.
   - Idempotencia en dos niveles: clave de ejecución para reintentos técnicos y clave semántica en el dominio para intenciones duplicadas.
   - Aprobación y ejecución en una sola transacción.
   - Confirmaciones al cliente como mensajes de sistema ICU generados desde el resultado, con una guardia heurística sobre el texto del modelo.
   - `derivar_a_humano` siempre disponible y sin supervisión.

**Cambios sobre decisiones o documentos aprobados.** Cada uno requiere aprobación explícita:

| # | Cambio | Sobre | Motivo |
| :- | :- | :- | :- |
| A1 | `identity.membership_scopes` (tabla con FK) más `scope_mode`, en lugar de `memberships.branch_ids` (arreglo; "vacío = toda la organización") | ADR-0005 | Un arreglo no admite FK (incumple C2). "Vacío = todo" falla abierto: borrar la última sucursal del alcance da acceso a todas |
| A2 | Costos medidos en `cost_micros` (millonésimas) más moneda; los importes comerciales siguen en unidades menores | Convención de ADR-0001 ("importes en unidades menores") | Una llamada a un modelo cuesta fracciones de centavo; en unidades menores se redondea a cero |
| A3 | Nueva excepción de origen del contexto de tenant: creación de organización con `id` generado por el servidor | SEC-005, punto 8 | Sin organización en contexto no se puede insertar la organización bajo `WITH CHECK` |
| A4 | `messaging_allowances` de ADR-0003 se implementa como `usage.spend_limits` + `spend_counters` | ADR-0003, modelo de datos mínimo | Un solo mecanismo para IA y mensajería |
| A5 | Nuevo rol `app_ops_owner` (`NOLOGIN`), dueño de las funciones de operación de C13 | SEC-018 | Mismo patrón que `app_routing_owner` |

Sugerencia: el coordinador puede registrar A1 a A5 junto con la aprobación de US-014 y anotar A1 en el historial de ADR-0005. No justifican un ADR propio, salvo que el propietario lo prefiera.

## Decisiones vigentes aplicadas

- DEC-0003: el plan del MVP. La interfaz de la fase 1 expone organización y sucursal. Sin pagos online.
- DEC-0005, 0006 y 0007: número por organización. La plataforma paga WhatsApp, de ahí los límites de gasto. Sin historial ni contactos.
- DEC-0009: ADR-0001 (stack, RLS por transacción, Kysely, pg-boss, Zod), ADR-0003 (canal, `billing_mode`, regla 12), ADR-0004 (Render, PostgreSQL 18), ADR-0005 (Better Auth, membresías en `identity`, opción a) de SEC-019).
- Condiciones C2, C3, C5, C6, C8, C10, C13, C15 y C17; SEC-009, SEC-010, SEC-020 y SEC-025.

## Artefactos creados o modificados

- `docs/architecture/domain-model.md`: nuevo (US-014, Propuesto).
- `docs/architecture/assistant-tools-contract.md`: nuevo (US-015, Propuesto).
- `docs/handoffs/2026-12-13-us-014-015-software-architect.md`: este handoff.
- No se modificó ningún otro archivo, no se instaló nada y no se hicieron commits.

## Evidencia

- Revisión documental de las fuentes listadas. Las afirmaciones externas están citadas con fecha de consulta (2026-12-13).
- **No se ejecutó nada.** El SQL y el TypeScript son esbozos de diseño, no código probado. Las pruebas de §13 de US-014 y de §12 de US-015 están especificadas, no implementadas.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| ARQ-014-01 | Alta | Identidad de WhatsApp por BSUID. Diseñar con el teléfono como clave habría perdido o duplicado clientes. El teléfono puede faltar, y algunas plantillas de autenticación lo exigen | `business-analyst`: revisar US-070 y US-072 (la ficha puede no tener teléfono). `security-engineer`: el BSUID es un dato personal |
| ARQ-014-02 | Media | Allowlist de C2 ampliada: tablas `platform.*` de referencia, `platform_controls`, `ops_events` y tablas del migrador de Kysely | Revisión de `security-engineer` |
| ARQ-014-03 | Media | Dos excepciones de origen del contexto de tenant (invitación, ya aprobada en SEC-020; creación de organización, nueva, A3) | Revisión de `security-engineer`; limitar por lint quién usa esas funciones |
| ARQ-014-04 | Media | `token_ciphertext` legible por `app_runtime` (lo necesita `channels`). El límite es el lint y la revisión, no la base | `security-engineer` decide si alcanza o si se mueve a un rol propio de `channels` |
| ARQ-014-05 | Media | La sincronización de `booking_allocations.is_active` depende de un trigger | Prueba de invariante en CI (incluida) |
| ARQ-015-01 | Media | La guardia contra confirmaciones inventadas en el texto del modelo es heurística | Es defensa en profundidad. El control principal es el mensaje de sistema desde el resultado, más la evaluación de US-160 |
| ARQ-015-02 | Baja | Límites (pasos, costo por turno) sin presupuesto aprobado (US-007) ni modelo elegido (ADR-0002) | Ajustar al cerrar US-007 y ADR-0002 |
| ARQ-015-03 | Baja | Algunos proveedores de tool calling no aceptan todas las construcciones de JSON Schema (por ejemplo, `refine`) | Las restricciones cruzadas se verifican siempre en el servidor. Revisar en ADR-0002 |
| ARQ-014-06 | Informativa | En coexistencia, el negocio que escribe a contactos personales desde el celular genera conversaciones y fichas (SEC-025) | `business-analyst` define la exclusión. El modelo ya tiene `assistant_excluded` y `origin = 'business_phone'` |

Para `security-engineer` (paso 4): revisar la matriz RLS (§12.3), la allowlist (§12.4), las excepciones de contexto (§12.5), las pruebas CAT e ISO (§13), los privilegios por columna, el protocolo de reserva de costos (§9.3), la regla de coexistencia (§7.3) y, en US-015, D2 (nombres prohibidos), §4.2 (pasos), §6.2 (aprobación con el interlocutor original y el actor aprobador) y §7 (confirmaciones).

## Pendientes y preguntas para el propietario

Solo las que cambian el modelo. El detalle está en `domain-model.md` §15:

1. **Q1:** ¿La pizzería reserva una mesa concreta (asignada automáticamente) o un cupo de personas por franja? Recomendación: mesa concreta.
2. **Q2:** ¿La ficha de cliente es de la organización o de cada sucursal? Recomendación: de la organización.
3. **Q3:** ¿El personal conversa con el asistente por WhatsApp en la fase 1? Recomendación: no; solo clientes.
4. **Q4:** ¿Aprobás la regla de coexistencia (una respuesta desde el celular pausa al asistente 4 h, la pausa se extiende con cada respuesta, configurable, con devolución manual)? Recomendación: sí.
5. **Q5:** ¿Una reserva en nivel supervisado retiene el lugar hasta que se apruebe o venza? Recomendación: sí.
6. Aprobar los cambios A1 a A5 sobre decisiones vigentes.

Decisiones de producto, no de modelo, para `product-owner` o `business-analyst`:

- Niveles de autonomía por defecto: crear autónomo, modificar autónomo, cancelar supervisada.
- Vencimiento de las acciones pendientes.
- Comportamiento del asistente durante una derivación pendiente.
- Matriz de permisos por rol (US-032).

## Siguiente paso recomendado

1. `security-engineer`: revisión preventiva de ambos documentos (paso 4). En particular C2 (§12–13), las excepciones A3 y ARQ-014-04, y SEC-009 en el contrato.
2. Propietario: responder Q1 a Q5 y aprobar o rechazar A1 a A5.
3. `business-analyst`: incorporar a US-070, US-072, US-060, US-061 y US-045 las consecuencias del BSUID, la regla de coexistencia y los estados definidos acá.
4. Con todo aprobado: `development-engineer` arranca por la migración 0001 (roles, helpers y pruebas de catálogo C2 en CI) antes de cualquier tabla de negocio, como exige C2.
