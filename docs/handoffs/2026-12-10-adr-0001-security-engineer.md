# Handoff — Revisión preventiva de seguridad del ADR-0001

- **Agente:** security-engineer
- **Fecha:** 2026-12-10
- **Solicitud / tarea:** revisión preventiva (paso 4) del ADR-0001 propuesto, con foco en RLS por transacción, `SECURITY DEFINER` para webhooks, firma y deduplicación de webhooks, jobs con `organization_id`, pg-boss en la misma base, supply chain, secretos y tokens de Meta por organización (DEC-0005), separación SPA/API y H-01.
- **Entradas consultadas:** `CLAUDE.md`, `docs/governance/working-agreement.md`, `docs/product/vision.md`, `docs/architecture/adr/ADR-0001-stack-aplicacion.md`, `docs/handoffs/2026-12-10-adr-0001-software-architect.md`, `docs/product/plan-mvp-fase-1.md` §6–§7 y backlog, `docs/decisions/decision-log.md` (DEC-0003, DEC-0005), `docs/product/us-006-guia-alta-whatsapp.md`, `docs/security/risk-acceptances.md`; fuentes oficiales (PostgreSQL, Meta, pnpm, pg-boss, OWASP) consultadas el 2026-12-10.
- **Veredicto (solo QA/Security):** **Aprobado con condiciones** (Aprobado con observaciones, con condiciones obligatorias C1–C8). No hay objeción bloqueante sobre la elección de stack. Hay bloqueos condicionales por historia (ver tabla).

## Resultado

La alternativa A es adecuada para un producto multi-tenant y preferible a Next.js full-stack desde seguridad. Encontré 12 hallazgos: 0 Críticos, 5 Altos, 4 Medios, 2 Bajos y 1 Informativo. Los Altos son brechas de diseño que se resuelven dentro del stack propuesto, pero tienen que estar cerradas antes de implementar las historias afectadas. El más concreto es SEC-002: con `FORCE RLS`, una función `SECURITY DEFINER` cuyo dueño es `app_migrator` también queda sujeta a RLS, así que el diseño de resolución de tenant del webhook no funciona tal como está escrito.

Detalle completo: `docs/security/2026-12-10-revision-adr-0001.md`.

## Hechos

- PostgreSQL (docs 19): superusuarios y roles con `BYPASSRLS` saltean RLS; el dueño también, salvo con `FORCE ROW LEVEL SECURITY`. Sin política hay default-deny. Las funciones nuevas tienen `EXECUTE` para `PUBLIC` por defecto, y las `SECURITY DEFINER` requieren `search_path` fijo.
- Meta: los webhooks se firman con HMAC-SHA256 y el app secret en `X-Hub-Signature-256`. Los lotes pueden tener hasta 1000 actualizaciones y los reintentos duran hasta 7 días, así que hay duplicados. mTLS es opcional. En Embedded Signup, el WABA ID y el phone number ID se obtienen por session logging o por API, y el código se intercambia server-to-server. Embedded Signup v2 y v3 se deprecaron el 2026-10-15.
- pg-boss: `migrate` y `createSchema` vienen en `true` por defecto, y con eso el rol de runtime necesitaría DDL.
- pnpm: la página de supply chain documenta `minimumReleaseAge` (1440 por defecto), `strictDepBuilds`, `allowBuilds`, `blockExoticSubdeps` y `trustPolicy`. Los valores por defecto difieren respecto de la documentación 10.x.
- Marcos citados: OWASP Top 10:2025 (A01–A10) y OWASP ASVS 5.0.0 (2025-05-30). La Ley 25.326 sigue vigente y hay proyectos de reemplazo sin aprobación verificada.
- `crear-project.sh` (sin trackear): el grep de patrones de secretos dio 0 coincidencias. Fue una revisión superficial, fuera del alcance de la tarea.

## Supuestos

- El listener de session logging de Embedded Signup corre en el navegador, así que los IDs que recibe la API están controlados por el cliente (SEC-003). Si es falso, el riesgo baja, pero la verificación en servidor sigue siendo barata y recomendable. Reversible: sí.
- `current_setting('app.organization_id', true)` devuelve `''` en una sesión reutilizada después de un `SET LOCAL` (SEC-005). Se verifica en el spike de M1. Reversible: sí.

## Propuestas (requieren aprobación)

- Condiciones C1–C8 (§4 del documento de revisión) como criterio de entrada de las historias afectadas.
- Que software-architect agregue al ADR o a US-014 una remisión a C2, C3 y C8, y corrija el punto `SECURITY DEFINER` + `FORCE RLS`.
- Requisitos mínimos para ADR-0005 (autenticación), listados en SEC-001.

## Decisiones vigentes aplicadas

- DEC-0003 (plan y §7.1 como base del threat model), DEC-0005 (Tech Provider, tokens por organización).

## Artefactos creados o modificados

- `docs/security/2026-12-10-revision-adr-0001.md`: nuevo (threat model resumido, SEC-001 a SEC-012, condiciones y riesgos residuales).
- `docs/handoffs/2026-12-10-adr-0001-security-engineer.md`: este archivo.

## Evidencia

Fue una revisión de diseño sobre documentos y fuentes oficiales. No hay código ni configuración, y no ejecuté pruebas. Todos los hallazgos son riesgos de diseño, no vulnerabilidades confirmadas en ejecución.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| SEC-001 | Alta | Autenticación y sesiones del panel sin definir (H-01) | ADR-0005 aprobado y revisado antes de US-030/032 (C1). Bloquea el inicio de EP-04 |
| SEC-002 | Alta | Ruteo de tenant del webhook: `SECURITY DEFINER` + `FORCE RLS` no funciona como está escrito; falta `search_path`, `REVOKE PUBLIC` y resolución por entrada del lote | Tabla de ruteo de plataforma, dueño dedicado sin bypass, pruebas (C3). Bloquea US-050 |
| SEC-003 | Alta | Embedded Signup: un tenant podría reclamar el número de otro si la API confía en los IDs del cliente | Verificación con Graph API, `state` ligado a la organización, `UNIQUE` global (C5). Bloquea el primer alta real |
| SEC-004 | Alta | Custodia de tokens de negocio por organización y del app secret único | Cifrado a nivel aplicación con clave en KMS, gestor de secretos, redacción, rotación (C6). Bloquea guardar el primer token real |
| SEC-005 | Alta | RLS: faltan `WITH CHECK`, tablas hijas, FKs compuestas, vistas `security_invoker`, contexto vacío, consultas fuera de `withTenant` | Pruebas de catálogo y de pool en CI (C2). Bloquea la primera migración de negocio |
| SEC-006 | Media | pg-boss: tablas sin RLS compartidas, DDL por defecto, retención, singleton keys | Payloads solo con IDs, `migrate:false`, claves con organización (C8) |
| SEC-007 | Media | Webhooks: raw body por ruta, tiempo constante, dedup ≥ 7 días, replay sin timestamp | Pruebas de firma y dedup (C4) |
| SEC-008 | Media | Supply chain npm/pnpm y GitHub Actions | Configuración explícita de pnpm, Actions por SHA, escaneo de secretos y auditoría (C7) |
| SEC-009 | Media | El modelo no debe poder elegir tenant, rol ni identidad en herramientas | Esquemas de herramientas sin esos campos; prueba sobre el registro (US-015) |
| SEC-010 | Baja | `LISTEN/NOTIFY` no respeta RLS | Payload solo con IDs; SSE filtra y relee bajo RLS (EP-07) |
| SEC-011 | Baja | `VITE_*` en el bundle, CORS/CSP, widget público, logs | Reglas en el primer PR de `web` y en `platform/http` |
| SEC-012 | Informativa | Migraciones mayores (Fastify 6, TS 7) y spike de encolado transaccional | Pruebas de seguridad en CI antes de migrar; prueba de rollback del encolado |

## Pendientes y preguntas para el propietario

1. ¿Abrimos ADR-0005 de autenticación (C1)? Es condición para empezar EP-04.
2. MFA para propietario y administrador: ¿opcional en el piloto y obligatoria antes de sumar negocios externos? Recomiendo que sí.
3. ¿Querés evaluar mTLS para los webhooks de Meta en ADR-0003/ADR-0004? Es opcional y no lo exijo para el piloto.
4. Aceptás o no el riesgo residual de concentrar datos y cola en una sola base (§5 del documento). Lo considero aceptable para el piloto con SEC-004 y SEC-006 implementados.

## Siguiente paso recomendado

- software-architect: incorporar la remisión a C2, C3 y C8 al ADR o a US-014, y corregir el párrafo `SECURITY DEFINER`. Después, redactar ADR-0005.
- product-owner: seguir con la validación de costo y valor del ADR-0001.
- Propietario: decidir sobre el ADR-0001 con este veredicto.
- security-engineer: reverificar C2–C8 cuando existan PRs, y revisar ADR-0003 y ADR-0004 por la custodia de secretos (KMS) y el modelo de Tech Provider.
