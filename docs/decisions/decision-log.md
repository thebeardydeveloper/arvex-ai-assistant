# Registro de decisiones

Solo el coordinador escribe en este archivo, y solo para registrar decisiones que el propietario aprobó explícitamente. Las decisiones no se borran: cuando una cambia, se agrega una nueva entrada que la reemplaza y se marca la anterior.

| ID | Fecha | Decisión | Contexto / motivo | Aprobada por | Reemplaza | Documentos afectados |
| :- | :- | :- | :- | :- | :- | :- |
| DEC-0001 | 2026-12-10 | Adoptar la descripción del proyecto como visión vigente (`docs/product/vision.md`) y las instrucciones permanentes como acuerdo de trabajo (`docs/governance/working-agreement.md`). | Base de referencia para todos los agentes. | Propietario (definición del proyecto) | — | `CLAUDE.md` |
| DEC-0002 | 2026-12-10 | Configurar un equipo de seis subagentes de Claude Code (product-owner, business-analyst, software-architect, development-engineer, qa-engineer, security-engineer) coordinados por la sesión principal, con el flujo y las objeciones bloqueantes definidos en `CLAUDE.md`. | Solicitud del propietario. | Propietario (solicitud; pendiente de revisión del PR) | — | `CLAUDE.md`, `.claude/` |
| DEC-0003 | 2026-12-10 | Aprobar el plan del MVP fase 1 (`docs/product/plan-mvp-fase-1.md`): hitos M0–M4, corte piloto P0, backlog y estructura del GitHub Project. Pilotos: pizzería y estética del propietario; canal inicial WhatsApp; sin pagos online en fase 1; desarrollo por agentes con supervisión del propietario; estrategia técnica de §6 como base para los ADR (no aprueba stack). | Planificación de la fase 1. Presupuesto de IA e infraestructura pendiente (US-007). | Propietario (tarjeta de decisión en el hilo del proyecto, 2026-12-10) | — | `docs/product/plan-mvp-fase-1.md` |

## Decisiones pendientes

- Stack tecnológico, proveedores de infraestructura y modelos de IA: **sin decidir** (ADR de M0).
- Presupuesto mensual de IA e infraestructura para el piloto: **sin decidir** (US-007).
