# Handoff — ADR-0001 stack de aplicación y forma de la solución

- **Agente:** software-architect
- **Fecha:** 2026-12-10
- **Solicitud / tarea:** redactar ADR-0001 (US-010, M0) en estado Propuesto: lenguaje/runtime, backend, frontend, acceso a datos y migraciones, cola/jobs, estructura del monolito modular, testing y CI.
- **Entradas consultadas:** `CLAUDE.md`, `docs/product/vision.md`, `docs/governance/working-agreement.md`, `docs/product/plan-mvp-fase-1.md` (§3, §4, §6, §7, §8, §9), `docs/decisions/decision-log.md`, `docs/templates/adr.md`, fuentes oficiales citadas en el ADR (consultadas el 2026-12-10).

## Resultado

Recomiendo la alternativa A, TypeScript full-stack:
- Node.js 26 LTS (24 LTS si el hosting no ofrece la 26) y Fastify 5.x, con una imagen y dos procesos, `api` y `worker`.
- React 19 + Vite 8 como SPA.
- PostgreSQL 18 con RLS por transacción, Kysely y migraciones en SQL explícito.
- pg-boss 12.x, Zod compartido, Vitest con PostgreSQL real, Playwright y GitHub Actions, en un monorepo pnpm.

Descarté Python (FastAPI) + React, Next.js full-stack, NestJS y posponer la decisión.

## Hechos

- No hay stack aprobado. P7 aprueba el monolito modular solo como base (DEC-0003).
- Versiones verificadas al 2026-12-10:
  - Node 26 LTS; PostgreSQL 18.7 (19.0 salió el 2026-11-19).
  - TypeScript 7.0 (2026-07-08); Fastify 5.12.8 (v6 en alpha); React 19.3.0.
  - Kysely 0.29.9; Drizzle 1.0.0-rc.6; pg-boss 12.41.0.
  - Fuentes en la sección Referencias del ADR.
- Prisma ORM 7 no tiene RLS nativa; el issue prisma/prisma#12735 sigue abierto.

## Supuestos

- El hosting de ADR-0004 permite un proceso worker persistente. Si es falso, hay que replantear el worker y el programador. Reversible: sí.
- El volumen del piloto es bajo y alcanza con una sola PostgreSQL para datos y cola. Si es falso: Redis/BullMQ. Reversible: sí, porque la cola está detrás de `platform/jobs`.
- Los proveedores de IA finalistas tienen SDK en TypeScript o se usa HTTP directo (se confirma en ADR-0002). Reversible: sí.
- El envío transaccional de pg-boss funciona con la conexión de Kysely. Hay que verificarlo en un spike de M1. Reversible: sí.

## Propuestas (requieren aprobación)

- ADR-0001 completo, en estado Propuesto.
- Agregar un ADR-0005, o un anexo, sobre autenticación del panel (H-01).

## Decisiones vigentes aplicadas

- DEC-0003 (plan, P1–P7) y DEC-0004.

## Artefactos creados o modificados

- `docs/architecture/adr/ADR-0001-stack-aplicacion.md`: nuevo.
- `docs/handoffs/2026-12-10-adr-0001-software-architect.md`: este archivo.

## Evidencia

Revisé documentos y fuentes web. No hay código ni pruebas ejecutadas, porque no corresponde en esta fase.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| H-01 | Alta | Ningún ADR de M0 cubre la autenticación del panel | ADR-0005 con revisión de security-engineer |
| H-02 | Alta | RLS mal configurada: tabla sin política, rol con bypass o `SET` sin `LOCAL` | Revisión de security-engineer; prueba automática de cobertura de RLS en CI |
| H-03 | Media | Supply chain de npm | Lockfile, versiones fijas, auditoría y escaneo de secretos en CI (herramientas a definir por security-engineer) |
| H-04 | Media | Versiones mayores en transición: TS 7 con la cadena de lint, Fastify 6 en alpha | Fijar versiones en el primer PR; planificar la migración |
| H-05 | Alta (configuración) — **Corregido** | `.claude/hooks/restrict-writes.sh` usaba `realpath -m` (GNU) y en macOS bloqueaba toda escritura de los agentes con hook | Corregido con aprobación del propietario: el hook ahora normaliza rutas con python3 en macOS (informado por el coordinador el 2026-12-10). Este handoff y el ADR se escribieron después de la corrección |

## Pendientes y preguntas para el propietario

1. Q1: ¿Next.js solo como frontend, o React + Vite (lo que recomiendo)?
2. Q2: ¿estás de acuerdo con una cola sobre PostgreSQL (pg-boss) en lugar de Redis?
3. Q3: ¿el repo es privado y en qué plan de GitHub? Solo afecta el costo de CI.
4. ¿Abrimos un ADR-0005 de autenticación (H-01)?

## Siguiente paso recomendado

1. security-engineer revisa el ADR, con foco en RLS, webhooks, jobs, supply chain y H-01.
2. product-owner valida costo y valor.
3. El propietario decide.
4. ADR-0004 debe confirmar que el hosting permite un worker persistente.
