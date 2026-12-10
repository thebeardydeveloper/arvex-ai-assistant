# Documentación del proyecto

| Carpeta | Contenido | Responsable de escritura |
| :- | :- | :- |
| `governance/` | Acuerdo de trabajo aprobado por el propietario | Propietario (vía coordinador) |
| `product/` | Visión, backlog, roadmap, alcance del MVP, métricas | `product-owner` (propuestas); `vision.md` solo con aprobación del propietario |
| `requirements/` | Requisitos, historias, casos de uso, criterios de aceptación | `business-analyst` |
| `architecture/` | Diseño, modelo de dominio y datos, contratos | `software-architect` |
| `architecture/adr/` | Architecture Decision Records | `software-architect` |
| `security/` | Threat models, hallazgos `SEC-*`, aceptaciones de riesgo | `security-engineer` (aceptaciones: coordinador) |
| `qa/` | Estrategia y planes de prueba, hallazgos `QA-*` | `qa-engineer` |
| `implementation/` | Notas de implementación y cambios | `development-engineer` |
| `handoffs/` | Entregables entre agentes que deben persistir | Todos |
| `decisions/` | Registro de decisiones aprobadas | Coordinador |
| `templates/` | Plantillas de entregables | Coordinador |

Identificadores: `REQ-<área>-<nnn>`, `US-<nnn>`, `AC-<nnn>`, `ADR-<nnnn>`, `QA-<nnn>`, `SEC-<nnn>`, `DEC-<nnnn>`.

Estados: `Borrador` → `Propuesto` → `Aprobado` / `Rechazado` / `Reemplazado`. Solo el propietario aprueba.
