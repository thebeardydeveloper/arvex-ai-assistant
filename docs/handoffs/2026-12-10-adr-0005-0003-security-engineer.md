# Handoff — Revisión preventiva de seguridad de ADR-0005 (autenticación del panel) y ADR-0003 (pago de WhatsApp)

- **Agente:** security-engineer
- **Fecha:** 2026-12-10
- **Solicitud / tarea:** Revisión preventiva de ADR-0005 (Better Auth sobre Fastify, sesiones en PostgreSQL, TOTP), con foco en C1/SEC-001, avisos de Better Auth en 2026, hash del token de sesión, cookies, CSRF, MFA, invitaciones, recuperación, enumeración, rate limiting, membresías/organización activa/RLS, email transaccional y la alternativa propia (Lucia). Revisión de ADR-0003 actualizado: abuso de gasto, límites fuera del modelo, custodia de credenciales del partner y de Meta, descarte del historial.
- **Entradas consultadas:** `CLAUDE.md`, `docs/decisions/decision-log.md`, `docs/security/2026-12-10-revision-adr-0001.md`, `docs/architecture/adr/ADR-0005-autenticacion-panel.md`, `docs/architecture/adr/ADR-0003-canal-whatsapp.md`, `docs/handoffs/2026-12-10-adr-0003-0005-software-architect.md`, `docs/security/risk-acceptances.md`, `docs/templates/`. Fuentes externas en §8 de la revisión.
- **Veredicto (solo QA/Security):**
  - **ADR-0005: Aprobado con observaciones** (condiciones C9–C13).
  - **ADR-0003: Aprobado con observaciones** para la integración y la etapa 1 (piloto `owner_paid`), **con objeción bloqueante condicionada**: SEC-022 (Alta) bloquea activar `partner_credit_line` (etapa 2) hasta cumplir C14 o hasta que el propietario acepte el riesgo.

## Resultado

Informe completo: `docs/security/2026-12-10-revision-adr-0005-0003.md`.

- **ADR-0005:** cumple SEC-001 en diseño. Recomiendo la alternativa A (Better Auth) frente a B (propia). El token de sesión se guarda en claro (confirmado en el código), pero la cookie lleva firma HMAC: el riesgo es Medio, no justifica B. Hay que cerrar cuatro brechas antes de mergear US-030/US-032. Para las membresías sin contexto de tenant elijo la opción a), con condiciones. Con esta revisión, C1 queda cumplida del lado de seguridad; falta la aprobación del propietario.
- **ADR-0003:** la regla 12 es un buen control determinista, pero solo cubre lo que envía nuestra app. Con la línea compartida, la plataforma responde por todo el gasto de la WABA (cualquier app, altas fuera de banda, línea que sigue compartida después de la baja o del impago).

## Hechos

- Better Auth guarda `token: generateId(32)` sin hash y busca por igualdad (`internal-adapter.ts`, rama main, 2026-12-10). La cookie se escribe con `setSignedCookie(..., ctx.context.secret)` y se valida con `readSignedCookie` (`cookies/index.ts`).
- Better Auth no tiene expiración absoluta de sesión: el refresco desliza `expiresAt` (`session.ts`).
- Valores por defecto: `SameSite=Lax`, `HttpOnly`, prefijo `__Secure-` con HTTPS, sin `__Host-`; rate limit en memoria, 100/10 s, sign-in y 2FA 3/10 s, IP desde `X-Forwarded-For`; `revokeSessionsOnPasswordReset` apagado; sign-up responde 422 si el email existe, salvo con `requireEmailVerification`/`autoSignIn: false`; contraseña mínima de 8; scrypt; secreto TOTP cifrado con XChaCha20-Poly1305; `trustDevice` (30 días) como parámetro de la request; los campos adicionales de la sesión se pueden modificar con `updateSession` desde el cliente (docs de Better Auth, 2026-12-10).
- Avisos de 2026: 14 en junio (2026-06-02) y 12 en noviembre (2026-11-03, corregidos en 1.7.16), más CVE-2026-67337 (bypass de 2FA con `cookieCache`, corregido en 1.4.9). Con la configuración del ADR aplica solo uno (enlaces de cambio de email), ya corregido. La última versión en npm es 1.7.30.
- Lucia hoy es un archivo de referencia que guarda SHA-256 del secreto de sesión; cubre solo sesiones.
- Meta: el Solution Partner "is liable for and will pay Meta for all WhatsApp Business Platform spend made by these businesses"; no se documentan topes por WABA; en una Multi-Partner Solution, un partner puede obtener el business token del cliente con su system token. Gupshup documenta que asigna la línea automáticamente con el Solution ID.
- Ley 25.326 vigente; no se encontró reforma aprobada al 2026-12-10.

## Supuestos

- Un negocio cliente puede enviar por otra app o proveedor con la línea compartida — impacto si es falso: SEC-022 baja a Media — reversible: sí (se confirma con el partner y con Meta).
- El proxy de Render no garantiza un `X-Forwarded-For` confiable sin configuración — impacto si es falso: SEC-016 baja a Baja — reversible: sí.
- `updateSession` no respeta `input: false` — impacto si es falso: alcanza con `input: false`, pero igual se recomienda bloquear la ruta — reversible: sí.

## Propuestas (requieren aprobación)

- Better Auth (A) con las condiciones C9–C12 — motivo: menos código de seguridad propio, riesgo del token en claro acotado por la cookie firmada — alternativas: B (Lucia), mejor solo ante "base + secreto comprometidos".
- Opción a) de membresías con las condiciones de SEC-019 — alternativa: b), más código y datos duplicados.
- Rol `app_platform_ops` con funciones auditadas para operaciones privilegiadas (SEC-018).
- Criterios de partner adicionales (a)–(e) y 9–11, conciliación de gasto independiente y asignación de la línea solo a organizaciones con suscripción activa (SEC-022, SEC-024).

## Decisiones vigentes aplicadas

- DEC-0003, DEC-0005, DEC-0006, DEC-0007, DEC-0008.
- Condiciones C1–C8 de `docs/security/2026-12-10-revision-adr-0001.md`.

## Artefactos creados o modificados

- `docs/security/2026-12-10-revision-adr-0005-0003.md` — nuevo: threat model, hallazgos SEC-013 a SEC-025, condiciones C9–C17.
- `docs/handoffs/2026-12-10-adr-0005-0003-security-engineer.md` — este handoff.
- No se modificaron los ADR ni se hicieron commits.

## Evidencia

Revisión documental de los ADR y lectura del código fuente público de Better Auth y de las páginas oficiales de Better Auth, Meta y Lucia el 2026-12-10. No se ejecutaron pruebas (no hay código de producto) ni hubo acceso a sistemas externos más allá de la lectura de páginas públicas.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| SEC-022 | **Alta** (bloquea la etapa 2) | La línea compartida expone a la plataforma a gasto por fuera de su app, a altas fuera de banda y a la ventana posterior a una baja o un impago | C14: preguntas al partner, alta verificada en el servidor, conciliación diaria, revocación con SLA |
| SEC-013 | Media | Token de sesión en claro (cookie firmada) | C9: custodia del secreto, plugins prohibidos, prueba de token sin firma |
| SEC-014 | Media | `active_organization_id` modificable por `/api/auth/update-session` | C10: `input: false` + bloquear la ruta |
| SEC-015 | Media | Expiración absoluta, política de MFA y `trustDevice` no aplican en `/api/auth/*` | C10: hooks dentro de Better Auth |
| SEC-016 | Media | IP del rate limit falsificable; el bloqueo por cuenta permite DoS y enumeración | C11 |
| SEC-017 | Media | Valores por defecto contrarios a la intención del ADR (reset, enumeración, Origin, contraseña) | C12 |
| SEC-018 | Media | Operaciones de plataforma (recuperación de 2FA, piloto interno, umbrales) sin mecanismo | C13 |
| SEC-023 | Media | Regla 12: reserva, reintentos, topes absolutos, interruptores, inundación entrante | C15 |
| SEC-024 | Media | El partner como límite de confianza: activos, token del cliente, respaldo por su API | C16 |
| SEC-019 | Baja | Membresías opción a): filtros explícitos, visibilidad de organizaciones, solo activas | C10 |
| SEC-020 | Baja | Invitaciones: excepción de tenant documentada, revalidación del invitador | Criterios de US-032 |
| SEC-025 | Baja | Allowlist de campos de webhook; chats personales en coexistencia | C17; US-021 |
| SEC-021 | Informativa | Política de versiones y avisos de Better Auth | Versión actual (1.7.30), SLA de parches |

## Pendientes y preguntas para el propietario

1. **ADR-0003, SEC-022 / Q-SEC-2:** ¿la línea de crédito se asigna solo a organizaciones con suscripción paga activa? Recomendación: sí.
2. **Q-SEC-1:** ante gasto por fuera de la plataforma, ¿pausar los envíos automáticos o revocar la línea (corta toda la atención)? Recomendación: pausar enseguida y revocar si no se aclara en 24 h.
3. **Q-SEC-3:** ¿aceptás la recuperación de 2FA con espera de 24 h y confirmación de otro `owner` o de un canal registrado de antemano?
4. **ADR-0005 Q2:** MFA obligatoria para propietario y administrador antes de US-005. Recomendación de seguridad: sí.
5. Aprobación de ADR-0005 (C1) y de ADR-0003 en el decision-log.

## Siguiente paso recomendado

- `software-architect`: incorporar a los ADR las recomendaciones de §6 de la revisión (tabla de SEC-017, SEC-014/015, opción a) de membresías, versión de Better Auth; criterios de partner, conciliación y topes en ADR-0003).
- Coordinador: presentar los veredictos y las preguntas al propietario; sumar las preguntas (a)–(e) de SEC-022 a la cotización con Gupshup e Infobip.
- `development-engineer` (spike de M1): verificar los puntos "No verificado" de §8 (`list-sessions`, `input: false`, header de IP de Render, códigos de respaldo, parámetros de scrypt).
- `security-engineer`: reverificar C9–C12 en el PR de US-030 y C14 antes de la etapa 2.
