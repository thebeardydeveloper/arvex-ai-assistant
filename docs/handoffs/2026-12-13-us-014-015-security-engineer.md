# Handoff: revisión preventiva de seguridad de US-014 (modelo de dominio) y US-015 (contrato de herramientas)

> **Adenda del 2026-12-14: reverificación de la v2.** Detalle en §10 de `docs/security/2026-12-13-revision-us-014-015.md`.
>
> - **Veredictos:** US-014 v2 y US-015 v2 siguen en **Aprobado con observaciones**.
> - **SEC-026:** en diseño, la objeción **se levanta** y A5 queda aceptable. Como condición de implementación (C18), **sigue vigente**: bloquea las migraciones 0001, 0004 y 0006 hasta tener evidencia de CI y mi reverificación sobre el código.
> - **SEC-027 a SEC-039:** verificados en diseño. Siguen pendientes Q-SEC-4, Q-SEC-5 y Q-SEC-6 del propietario.
> - **Observaciones nuevas, todas Bajas:**
>   - SEC-040: la política sobre `organizations` usa `id`; precondición de `redact_pending_actions`; validación de `settle_platform_spend`; retención del contador de altas.
>   - SEC-041: `review_status` y `assistant_involved` fallan abiertos.
>   - SEC-042: comparación estricta de `allowed_link_domains`.
> - **Pendiente del coordinador:** SEC-026, punto 5 (`CLAUDE.md` o guía de desarrollo), al empezar el desarrollo.

- **Agente:** security-engineer
- **Fecha:** 2026-12-13
- **Solicitud / tarea:** Revisión preventiva (paso 4) de `docs/architecture/domain-model.md`, de `docs/architecture/assistant-tools-contract.md` y del handoff del arquitecto. El pedido cubre:
  - C2, C3, C5 y C6;
  - los riesgos ARQ-014-02, 03 y 04 y ARQ-015-01 y 02;
  - los cambios A1 a A5;
  - el BSUID, la pausa en coexistencia y SEC-025;
  - en el contrato: SEC-009, prompt injection, idempotencia, acciones supervisadas y `derivar_a_humano`.
- **Entradas consultadas:**
  - `CLAUDE.md` y `docs/decisions/decision-log.md` (DEC-0001 a DEC-0009);
  - mis revisiones anteriores (`docs/security/2026-12-10-revision-adr-0001.md` y `docs/security/2026-12-10-revision-adr-0005-0003.md`);
  - `docs/security/risk-acceptances.md`, que está vacío;
  - ADR-0003 y ADR-0005, en las secciones de modelo de datos;
  - los tres documentos objeto de la revisión;
  - PostgreSQL 18 (RLS), Meta (BSUID) y OWASP LLM Top 10 2025, consultados el 2026-12-13.
- **Veredicto (solo QA/Security):**
  - **US-014: Aprobado con observaciones**, con una **objeción bloqueante condicionada** (SEC-026, Alta) que aplica a la migración 0001 (CAT-07 ampliado) y a la 0006. No bloquea aprobar el documento.
  - **US-015: Aprobado con observaciones.**

## Resultado

- Detalle completo en `docs/security/2026-12-13-revision-us-014-015.md`.
- Hallazgos: 0 Críticos · 1 Alto · 7 Medios · 5 Bajos · 1 Informativo (SEC-026 a SEC-039).
- Condiciones nuevas: C18 a C25. Las condiciones C1 a C17 siguen vigentes.
- El modelo cumple a nivel de diseño la línea base de C2:
  - PK y FK compuestas, `WITH CHECK`, `ENABLE`/`FORCE`;
  - vistas con `security_invoker`;
  - allowlist con comparación exacta.
- También cumple C3, C5 y C6, con precisiones.
- El defecto principal es que las funciones de operación (A5) y la conciliación de rutas no funcionan con `FORCE RLS` tal como están escritas, y la prueba de catálogo no detecta el arreglo más probable (`BYPASSRLS` en un rol `NOLOGIN`). Es el mismo patrón que tenía SEC-002.

## Hechos

- **[PostgreSQL 18, Row Security Policies, 2026-12-13]**:
  - con RLS, todo acceso "must be allowed by a row security policy";
  - `FORCE` somete al dueño;
  - solo los superusuarios y los roles con `BYPASSRLS` la saltean;
  - las políticas aplican a los roles de `TO`, con herencia de membresía;
  - las verificaciones de unicidad y de FK "always bypass row security" y pueden filtrar información por canales encubiertos.
- **[Meta, Business-scoped user IDs, 2026-12-13]**:
  - el BSUID es único por par portfolio-usuario;
  - existe un BSUID padre (`US.ENT.`) compartido entre portfolios;
  - el teléfono se omite con nombre de usuario, salvo que haya habido contacto en los últimos 30 días o que la persona esté en la agenda;
  - un cambio de número genera un BSUID nuevo, con `previous_user_id` opcional;
  - el envío por BSUID está disponible desde julio de 2026.
- **[OWASP, genai.owasp.org, 2026-12-13]** La versión vigente de OWASP Top 10 for LLM Applications es la 2025. LLM01 es Prompt Injection, LLM06 Excessive Agency, LLM09 Misinformation y LLM10 Unbounded Consumption.
- **[Proyecto]** ADR-0005 define `branch_ids` con "vacío = toda la organización". ADR-0003 define `messaging_allowances`. A1 y A4 los reemplazan.

## Supuestos

- Las organizaciones externas no conectan WhatsApp hasta la etapa 2 (SEC-022 sigue bloqueando). Si es falso, la exposición económica de SEC-028 sube y su severidad pasa a Alta. Reversible: sí.
- El número de coexistencia de los pilotos también se usa para chats personales. Si es falso, SEC-029 baja a Baja. Reversible: sí.
- La IA la paga la plataforma desde el primer turno del piloto. Si es falso, cambia el punto de control de C20. Reversible: sí.

## Propuestas (requieren aprobación)

- **Aprobar A1 a A5.**
  - A1 es una mejora de seguridad: falla cerrada y admite FK.
  - A2 y A4 son aceptables.
  - A3 es aceptable con las condiciones de SEC-035.
  - A5 es aceptable con la corrección de SEC-026.
- **Pausa en coexistencia (Q4):** opción (a). Falla en la dirección segura y no la puede manipular un cliente.
- **Retención en nivel supervisado (Q5):** opción (a), con el tope de reservas pendientes de SEC-039.
- **BSUID como identidad:** correcto y mejor para la privacidad. Condiciones en SEC-036. Las principales: nunca asociar fichas por teléfono (números reciclados), no persistir el BSUID padre y que la migración de identidad solo ocurra por mensaje de sistema del mismo portfolio.
- **`token_ciphertext` (ARQ-014-04):** se acepta que `app_runtime` lo lea, con AAD y salidas tipadas. Recomiendo moverlo a una tabla propia (SEC-034). Un rol de base aparte para `channels` no aporta lo suficiente.
- **Guardia heurística (ARQ-015-01):** aceptable como defensa en profundidad. Propongo que habilitar `autonomous_restricted` en el piloto dependa de una métrica de US-160 (SEC-033).

## Decisiones vigentes aplicadas

- DEC-0009: ADR-0001, 0003, 0004 y 0005 aprobados; C1 a C17 vigentes; SEC-022 sigue bloqueando la etapa 2.
- DEC-0006: la plataforma paga, de ahí el foco económico de SEC-028.
- DEC-0007: minimización, base de SEC-029.
- DEC-0005: coexistencia por organización.

## Artefactos creados o modificados

- `docs/security/2026-12-13-revision-us-014-015.md`: nuevo. Contiene el threat model, la verificación de C2, C3, C5 y C6, la evaluación de A1 a A5 y los hallazgos SEC-026 a SEC-039 con sus condiciones C18 a C25.
- `docs/handoffs/2026-12-13-us-014-015-security-engineer.md`: este handoff.
- No modifiqué los documentos del arquitecto ni hice commits.

## Evidencia

- Revisión documental de los tres documentos completos y de mis revisiones anteriores.
- Verificación en fuentes oficiales: PostgreSQL 18, Meta BSUID y OWASP LLM Top 10 2025.
- **No se ejecutó nada:** no hay código ni migraciones. Las pruebas de cada hallazgo están especificadas, no implementadas.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| SEC-026 | **Alta** (bloqueante condicionada) | Las funciones de operación (A5) y la conciliación de rutas no ven filas con `FORCE RLS` y políticas `TO app_runtime`. CAT-07 no cubre roles `NOLOGIN` ni la pertenencia entre roles, así que no detecta `BYPASSRLS` en `app_ops_owner` | Arquitecto: políticas `TO app_ops_owner` acotadas, contexto fijado dentro de la función, conciliación por organización, CAT-07 ampliado. Puntos de control: migraciones 0001 y 0006 |
| SEC-027 | Media | La clave de ejecución por ordinal no resiste el reintento del turno: el modelo vuelve a decidir y puede duplicar efectos | Diario del turno o cierre sin modelo si ya hubo efectos. Clave sin ambigüedad. Vencimiento de `IN_PROGRESS` |
| SEC-028 | Media | Los límites fallan abiertos sin fila, precio o tope de plataforma. Hay techos editables por la organización, suspensiones que se pueden levantar desde el panel y reservas huérfanas | Falla cerrada y topes provisorios antes del primer tráfico real |
| SEC-029 | Media | En coexistencia, los contactos personales se persisten, se ven en la bandeja y reciben respuestas. `assistant_excluded` actúa demasiado tarde | Minimización antes de persistir. Exclusión por `owner`/`admin`. Modo de arranque (Q-SEC-4) |
| SEC-030 | Media | `deactivate_channel_route` no está atada a la organización dueña de la ruta (denegación de servicio entre organizaciones). `register` no está atada a la sesión de alta consumida | Filtro por organización y `onboarding_session_id` |
| SEC-031 | Media | La aprobación no verifica el alcance por sucursal. `input` y `preview` se pueden modificar y no hay `version` | `authorize` con alcance, privilegios por columna, `If-Match` |
| SEC-032 | Media | D2 es una lista negra evadible. Hay contenido indirecto sin marcar. BSUID y teléfono pueden llegar al modelo. Las plantillas de sistema pueden interpolar texto del modelo. Hay enlaces en la salida. No está escrito que los ecos no disparan turnos | Allowlist de campos identificadores con regla de propiedad, más las mitigaciones 2 a 6 |
| SEC-033 | Media | La guardia de confirmaciones es heurística: no detecta paráfrasis ni estados intermedios | Comparación por familia y estado. Métrica de US-160 como criterio para habilitar el modo autónomo |
| SEC-034 | Baja | Falta el `INSERT` de `is_internal_pilot` en CAT-09. Hay condiciones para leer `token_ciphertext` | `REVOKE INSERT` por columna, AAD, tabla propia |
| SEC-035 | Baja | A3 tiene riesgo de reutilización y de abuso | La función no recibe el identificador, el `INSERT` va primero, hay límite de altas y lint |
| SEC-036 | Baja | Condiciones del BSUID; el identificador de chat web es débil | Sin asociación por teléfono, sin BSUID padre, chat web sin herramientas de reservas propias |
| SEC-037 | Baja | La prueba de supresión por `customer_id` no detecta datos ligados por `conversation_id` | Marca de datos personales en el catálogo y prueba |
| SEC-038 | Baja | La allowlist usa comodines y no declara privilegios. Falta CAT-12 (canal encubierto) | Enumerar, declarar privilegios, CAT-12 |
| SEC-039 | Informativa | Retención masiva de lugares; pruebas complementarias de `derivar_a_humano`; Q3 futura | Topes que cuenten las reservas pendientes |

## Pendientes y preguntas para el propietario

1. **Q-SEC-5:** topes provisorios de IA para el piloto, mientras US-007 no esté cerrado: uno diario de plataforma y uno por organización. Sin un valor, el asistente no se habilita (C20).
2. **Q-SEC-4:** modo de arranque en coexistencia. Las opciones son (a) responder a todos desde el día 1, o (b) un período inicial con revisión de contactos nuevos. Recomendación: **(b)**.
3. **Q-SEC-6:** que habilitar `crear_reserva` en modo autónomo en el piloto dependa del resultado de US-160. Mientras tanto, arranca supervisado. Recomendación: sí.
4. Aprobar A1 a A5; A5 con la corrección de SEC-026. Desde seguridad, Q4 = (a) y Q5 = (a).

## Siguiente paso recomendado

1. `software-architect`: incorporar a US-014 y US-015 las mitigaciones de diseño de SEC-026 (obligatoria), SEC-027, SEC-028, SEC-030, SEC-031 y SEC-032. Las de SEC-034 a SEC-038 se pueden sumar como criterios de las historias. Después, security-engineer reverifica SEC-026 sobre el documento.
2. `business-analyst`:
   - en US-060, US-070 y US-072, cubrir SEC-029 (exclusión, visibilidad, modo de arranque) y SEC-036 (sin teléfono, sin asociación por teléfono);
   - en US-043, cubrir SEC-031 (alcance del aprobador).
3. Coordinador: presentar al propietario Q-SEC-4 a Q-SEC-6 junto con Q1 a Q5 y A1 a A5.
4. `development-engineer`: la migración 0001 debe incluir CAT-07 ampliado (C18) y CAT-12 (SEC-038) desde el inicio.
