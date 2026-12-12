# Handoff — ADR-0003 (canal WhatsApp) y ADR-0004 (hosting, datos y entornos)

- **Agente:** software-architect
- **Fecha:** 2026-12-10
- **Solicitud / tarea:** redactar ADR-0003 (US-012) y ADR-0004 (US-013) en estado Propuesto, con precios y capacidades verificados en fuentes oficiales.
- **Entradas consultadas:** `CLAUDE.md`, `docs/governance/working-agreement.md`, `docs/product/vision.md`, `docs/product/plan-mvp-fase-1.md`, `docs/decisions/decision-log.md` (DEC-0003, DEC-0005), `docs/architecture/adr/ADR-0001-stack-aplicacion.md`, `docs/product/us-006-guia-alta-whatsapp.md`, `docs/product/us-007-escenarios-presupuesto.md`, `docs/templates/adr.md`, `docs/templates/handoff.md`. Fuentes externas listadas en cada ADR.
- **Veredicto (solo QA/Security):** no aplica.

## Resultado

- **ADR-0003:** se propone que la plataforma sea **Tech Provider directo con Cloud API**. Cada negocio conecta su número por Embedded Signup y paga sus mensajes a Meta con su propio medio de pago. Como respaldo temporal, si la App Review se traba, se usa **360dialog** (BSP con coexistencia documentada). Se descartan Twilio (cobra USD 0,005 también por mensaje entrante; coexistencia no verificada) y el esquema multi-partner como respaldo (igual exige App Review).
- **ADR-0004:** se propone **Render** con `api` + `worker` + PostgreSQL 18 por entorno, región **Virginia por defecto y sujeta a US-021** (Frankfurt si conviene un país adecuado). Costo estimado del piloto: **USD 85–190 por mes**. Se descartan AWS App Runner (cerrado a clientes nuevos), Railway (sin Sudamérica, base menos administrada) y, para el piloto, AWS/GCP/Azure (complejidad operativa) y Fly.io `gru` (madurez de su Postgres administrado y retención de backups no verificada; queda como segunda opción).

## Hechos

- Meta: los clientes de un Tech Provider pagan a Meta con su propio medio de pago; solo un Solution Partner tiene línea de crédito (Solution Providers overview, 2026-12-10).
- Meta: el límite de alta es de 10 cuentas por 7 días, y sube a 200 con verificación, App Review y Access Verification (Embedded Signup overview).
- Meta: la coexistencia tiene 20 mps fijos, webhooks `history`/`smb_app_state_sync`/`smb_message_echoes`, sincronización dentro de 24 h y una sola vez (Onboarding business app users).
- Meta: un Multi-Partner Solution comparte la línea de crédito del Solution Partner, pero la app del Tech Provider igual necesita App Review si accede a datos del cliente.
- Meta: la documentación de access tokens no indica vencimiento del business token.
- 360dialog: plan partner Starter USD 300 por mes con 5 números, 7 % de recargo en marketing y 4 % por pago con tarjeta (página sin fecha). Twilio: USD 0,005 por mensaje entrante o saliente (página "current as of September 2026").
- Render: PG 18 por defecto, `btree_gist`, PITR de 3 o 7 días según plan, background workers, regiones solo en EE. UU., Frankfurt y Singapur.
- Fly MPG: PG 18 (v2), `btree_gist`, PITR desde 2026-08-10, región `gru`.
- AWS App Runner cerró a clientes nuevos el 2026-04-30.
- AAIP: EE. UU., Brasil y Chile no son países adecuados; la UE y Canadá (sector privado) sí.

## Supuestos

- Verificación del negocio y App Review demoran de días a semanas — impacto si es falso: corre el piloto; existe el respaldo con 360dialog — reversible: sí.
- La latencia de red no es dominante (RTT no medido) — impacto si es falso: cambiar de región o de proveedor — reversible: sí, barato antes de M4.
- El business token no vence mientras la integración siga activa — impacto si es falso: hace falta un flujo de reconexión periódico — reversible: sí.
- Los costos de AWS, GCP y Azure en Sudamérica son estimaciones de juicio, no verificadas — impacto si es falso: ninguno sobre la recomendación, salvo que resulten mucho más baratos — reversible: sí.

## Propuestas (requieren aprobación)

- ADR-0003 alternativa A, con respaldo C (360dialog) — motivo: cero recargo, facturación de mensajes directa al negocio (US-007) y coexistencia (DEC-0005) — alternativas: B multi-partner, C Twilio/360dialog, posponer.
- ADR-0004 alternativa A (Render), región sujeta a US-021 — motivo: cumple R1–R6 con la menor carga operativa y dentro del presupuesto — alternativas: Fly `gru`, AWS ECS Express + RDS, GCP, Azure, Railway, posponer.
- No importar por defecto el historial de 180 días ni los contactos de coexistencia (ADR-0003, regla 8).
- Una app de Meta por entorno; datos reales nunca en staging ni en dev; deploy a prod manual con aprobación del propietario.
- Backup lógico semanal fuera de Render y simulacro de restauración mensual.

## Decisiones vigentes aplicadas

- DEC-0003 (plan del MVP, WhatsApp canal inicial), DEC-0005 (número por negocio, Embedded Signup, coexistencia o número nuevo).
- ADR-0001 está **Propuesto**, no aprobado: ambos ADR asumen su forma (imagen única con `api` + `worker`, pg-boss, PostgreSQL 18 con RLS). Si ADR-0001 cambia, revisar R1 y R2 de ADR-0004.

## Artefactos creados o modificados

- `docs/architecture/adr/ADR-0003-canal-whatsapp.md` — nuevo, Propuesto.
- `docs/architecture/adr/ADR-0004-hosting-datos-entornos.md` — nuevo, Propuesto.
- `docs/handoffs/2026-12-10-adr-0003-0004-software-architect.md` — este handoff.

## Evidencia

Revisión documental y consultas web del 2026-12-10, con las fuentes citadas en cada ADR. No se ejecutó código, no se midió latencia ni se crearon cuentas. No se pudieron obtener tablas de precios regionales oficiales de AWS, GCP ni Azure (las páginas no devolvieron el contenido).

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| R-01 | Alta | La App Review y la verificación del negocio de la plataforma son el camino crítico del piloto | Arrancar ya los pasos 1–3 de US-006; respaldo 360dialog definido |
| R-02 | Alta | Coexistencia: el asistente y el personal pueden responder la misma conversación (eco `smb_message_echoes`) | `business-analyst`: regla de pausa del asistente ante respuesta humana desde el celular (REQ de EP-07) |
| R-03 | Media | Clave maestra de business tokens como variable de entorno de Render, sin KMS | `security-engineer`: aceptar o pedir alternativa para el piloto |
| R-04 | Media | Transferencia internacional inevitable (hosting, Meta, IA) | US-021 define el mecanismo y si la base debe ir a un país adecuado |
| R-05 | Media | Embedded Signup: posible asociación de un número ajeno a una organización si no se valida la sesión | Estado firmado de un solo uso y validación server-side (ADR-0003) |
| R-06 | Baja | PITR de 7 días en Render | Backup lógico externo semanal (ADR-0004) |
| R-07 | Baja | DPA, certificaciones y red privada de Render no verificados | `security-engineer` verifica antes de datos reales |

## Pendientes y preguntas para el propietario

1. **¿Aprobás que la plataforma sea Tech Provider directo y que cada negocio pague sus mensajes a Meta con su tarjeta?** La alternativa es que la plataforma facture WhatsApp, lo que exige un Solution Partner y suma recargo. Depende de US-004 (precio).
2. **¿Aprobás Render como hosting del piloto, con región a confirmar por US-021?** Si preferís datos en Sudamérica aunque no evite la transferencia internacional, la segunda opción es Fly.io en São Paulo.
3. **¿Aceptás importar o no el historial de 180 días y los contactos al conectar en coexistencia?** La recomendación es no importarlos.
4. **¿Confirmás el techo de infraestructura de US-007 (USD 60–250 por mes)?** ADR-0004 estima USD 85–190.
5. **¿Autorizás contratar 360dialog solo si la App Review se traba?** No pagar nada antes (US-006 §5).

## Siguiente paso recomendado

- `security-engineer`: revisión preventiva de ADR-0003 (firma de webhooks, business tokens, Embedded Signup, historial) y ADR-0004 (secretos, acceso a la base, DPA de Render). R-03, R-05 y R-07.
- `business-analyst`: regla de convivencia humano/asistente en coexistencia (R-02) y retención de eventos de webhook (con US-021).
- Coordinador: presentar ambos ADR al propietario junto con ADR-0001. Si se aprueban, registrar en `decision-log.md`.
