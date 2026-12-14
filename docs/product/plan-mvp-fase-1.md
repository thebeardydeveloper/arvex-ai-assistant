# Plan del MVP — Fase 1

- **Estado:** Aprobado por el propietario el 2026-12-10 (DEC-0003)
- **Fecha:** 2026-12-10
- **Autor:** coordinador, con las perspectivas de producto, análisis, arquitectura, seguridad y QA
- **Fuentes:** `docs/product/vision.md` (§9 MVP), `docs/governance/working-agreement.md`, `docs/decisions/decision-log.md` (DEC-0001, DEC-0002)
- **Aprobación:** propietario, 2026-12-10, registrada como DEC-0003. Aprobar el plan no aprueba stack, proveedores ni modelos: cada ADR de M0 requiere su propia aprobación.

> Convención del documento: **[Hecho]** sale de un documento aprobado; **[Supuesto]** es algo que asumimos para avanzar y puede ser falso; **[Propuesta]** requiere aprobación; **[Pregunta]** necesita respuesta del propietario.

---

> **Actualización 2026-12-14 (DEC-0010, DEC-0014):** la pizzería piloto no tiene mesas; opera con pedidos para retiro o delivery. Las reservas y turnos del piloto aplican solo a la estética. La pizzería inicia en M2 con consultas y toma de pedido derivada al personal, y pedidos completos (EP-12) es lo primero de M3. Las menciones a reservas de mesa de la pizzería en este documento quedan reemplazadas por estas decisiones.

## 1. Resumen

La fase 1 entrega el MVP definido en la visión: atención al cliente con IA, turnos y reservas, pedidos y ventas, clientes, automatizaciones programadas, tareas y delegación, reportes y bandeja con intervención humana, para gastronomía y negocios de turnos en Argentina **[Hecho]**.

Ese alcance es amplio para un MVP. La propuesta es construirlo en cinco hitos (M0 a M4) y definir dentro de él un **corte de piloto** (prioridad P0): lo mínimo para poner un negocio real a atender clientes por WhatsApp con reservas y bandeja humana. El resto del MVP (P1) se completa con lo que aprenda el piloto **[Propuesta]**.

La pieza común más valiosa es **reservas y turnos**: la usan los dos rubros (un restaurante reserva mesas, un consultorio da turnos). Por eso va antes que pedidos, que solo aplica a gastronomía y arrastra importes y pagos **[Propuesta]**.

## 2. Objetivo y hipótesis a validar

**Objetivo de la fase 1:** demostrar que un negocio chico puede delegar en el asistente la atención de clientes y la gestión de reservas o pedidos, con menos trabajo humano y sin errores operativos, configurándolo sin conocimientos técnicos.

| # | Hipótesis | Cómo se mide en el piloto | Umbral orientativo **[Propuesta]** |
| :- | :- | :- | :- |
| H1 | El asistente resuelve la mayoría de las consultas sin humano | % de conversaciones cerradas sin derivación | ≥ 60 % |
| H2 | Las reservas creadas por IA no generan errores | Reservas duplicadas, superpuestas o fuera de horario | 0 por diseño (validación determinista) |
| H3 | El negocio ahorra tiempo real | Horas semanales de atención declaradas antes y después | ≥ 30 % menos |
| H4 | La configuración inicial es simple | Tiempo desde registro hasta la primera conversación útil | < 1 hora con plantilla |
| H5 | El costo por negocio es sostenible | Costo de IA + canal + infraestructura por negocio activo y por mes | Dentro del precio objetivo (a definir) |

Las métricas salen de §10 de la visión (tareas realizadas, horas ahorradas, errores, satisfacción, costos) **[Hecho]**; los umbrales son propuestas a validar con datos.

## 3. Alcance

### 3.1 Dentro de la fase 1

| Capacidad (visión §9) | Profundidad propuesta en fase 1 | Prioridad |
| :- | :- | :- |
| Atención al cliente con IA | Responder consultas con el conocimiento del negocio, crear y gestionar reservas/pedidos mediante herramientas, derivar a humano | P0 |
| Turnos y reservas | Recursos (mesas, profesionales, boxes), horarios, disponibilidad, crear/modificar/cancelar, confirmación y recordatorio | P0 |
| Bandeja con intervención humana | Ver conversaciones, tomar control, devolver al asistente, notas internas | P0 |
| Gestión de clientes | Ficha básica, historial de conversaciones, reservas y pedidos, consentimiento | P0 |
| Pedidos y ventas | Catálogo/menú, pedido para retiro o envío, estados del pedido, total calculado de forma determinista. Pago fuera del sistema, marcado manualmente (P3: sin pagos online) | P1 |
| Automatizaciones y acciones programadas | Plantillas predefinidas (recordatorio, confirmación, seguimiento post-visita, aviso de demora) con activación y parámetros | P1 |
| Tareas y delegación | Tareas asignables a personas o al asistente, con vencimiento, estado y seguimiento | P1 |
| Reportes y análisis | Panel con indicadores clave y consultas en lenguaje natural sobre datos del negocio | P1 |
| Conocimiento y configuración | Plantilla por rubro (gastronomía, turnos) + carga de información del negocio | P0 (plantilla) / P1 (entrevista asistida) |
| Controles indispensables | Niveles de autonomía por operación, auditoría, límites de consumo, suspensión inmediata | P0 |

### 3.2 Fuera de la fase 1 **[Propuesta]**

- Autonomía avanzada (perseguir objetivos). En fase 1: consultiva, supervisada y autónoma restringida.
- Constructor visual de procesos, automatizaciones creadas por lenguaje natural libre, marketplace, extensiones de terceros.
- Jerarquías completas en la interfaz (empresas, marcas, departamentos). El modelo de datos las contempla; la interfaz expone organización y sucursales.
- Canales adicionales: redes sociales, correo, voz, llamadas, apps móviles nativas.
- Cobro online integrado y facturación electrónica (P3: sin pagos online en fase 1).
- Billing automático del SaaS y planes autogestionados: durante el piloto se cobra de forma manual, pero el consumo se mide desde el día uno.
- Inventarios, RR. HH., contabilidad **[Hecho: fuera de prioridades iniciales]**.
- Internacionalización más allá de Argentina: se diseña para i18n (idioma, moneda, zona horaria) pero solo se implementa es-AR, ARS y `America/Argentina/Buenos_Aires`.

## 4. Decisiones del propietario

Respuestas de P1 a P5 dadas por el propietario el 2026-12-10 en el hilo del proyecto. Quedan como respuestas a este plan; se registran en `decision-log.md` cuando el plan se apruebe.

| # | Pregunta | Respuesta | Implicancia para el plan |
| :- | :- | :- | :- |
| P1 | ¿Hay negocios piloto concretos? | **Sí: una pizzería (gastronomía) y una estética (turnos), del propio propietario.** | Hay un piloto por rubro desde el inicio. Riesgo: al ser negocios propios, validan uso real pero no la adopción por un cliente externo ni la facilidad de incorporación sin acompañamiento. Se agrega US-005 para sumar 1 o 2 pilotos externos antes de decidir la fase 2. |
| P2 | ¿Canal inicial WhatsApp? | **Sí.** | WhatsApp Business Platform es el canal P0. El chat web queda como canal interno de pruebas (P1). El alta en Meta y la verificación de los dos negocios pasan a M0 (US-006), porque pueden demorar. |
| P3 | ¿Pagos online en fase 1? | **No.** | Pedidos se cobran fuera del sistema; el pago se marca a mano. US-115 sale de la fase 1. |
| P4 | ¿Quién desarrolla? | **Los agentes de Claude Code; el propietario supervisa.** | El cuello de botella pasa a ser la revisión y aprobación del propietario, no la escritura de código. Pesan más las pruebas automatizadas, la CI y los veredictos de QA/Security como filtro previo. Se recalibra §8. |
| P5 | ¿Presupuesto mensual para IA e infraestructura? | **Todavía sin decidir.** | Bloquea fijar límites de consumo y cerrar el ADR de modelos de IA (US-011). Se necesita al menos un rango antes de terminar M0; el ADR presentará costos estimados por escenario para ayudar a decidirlo. |
| P6 | ¿Rubro piloto principal? | Implícito en P1: **ambos**. | Reservas y turnos sirven a la estética y a las reservas de la pizzería; pedidos (M3) es específico de la pizzería. |
| P7 | ¿Aprobás la estrategia técnica de §6 como base para los ADR? | **Sí**, como punto de partida. | Cada ADR vuelve para aprobación del propietario. |

## 5. Hitos

| Hito | Objetivo | Entregables principales | Criterio de salida |
| :- | :- | :- | :- |
| **M0 — Definición** | Cerrar decisiones y requisitos del corte piloto | Respuestas P1–P7, requisitos `REQ-*` del corte P0, ADR de stack/IA/canal/hosting, threat model inicial, estrategia de QA | ADR aprobados y requisitos P0 en estado Aprobado |
| **M1 — Núcleo** | Plataforma multi-tenant con asistente funcionando en un canal | Organizaciones y permisos, núcleo de IA con herramientas y auditoría, canal WhatsApp/web, bandeja básica | Un negocio de prueba conversa con el asistente y un humano puede intervenir, con aislamiento entre organizaciones verificado |
| **M2 — Reservas y clientes** | Corte piloto completo | Turnos y reservas, clientes, conocimiento del negocio, plantilla por rubro, confirmaciones y recordatorios | QA y Security con veredicto Aprobado sobre el corte P0 |
| **M3 — Resto del MVP** | Completar el alcance P1 | Pedidos, automatizaciones, tareas, reportes, entrevista asistida | Criterios de aceptación P1 cumplidos |
| **M4 — Piloto** | Validar hipótesis con negocios reales | Onboarding de pilotos, monitoreo, ajustes, informe de resultados | Informe de H1–H5 y decisión sobre fase 2 |

M3 y M4 pueden solaparse: el piloto arranca con el corte P0 al cerrar M2 y las capacidades P1 se suman a medida que están listas **[Propuesta]**.

## 6. Estrategia técnica (propuesta, no decisión)

No hay stack aprobado **[Hecho]**. Esto es la dirección que propongo llevar a ADR; cada punto se decide en M0.

### 6.1 Forma de la solución

- **Monolito modular** con módulos de dominio separados (organizaciones, clientes, reservas, pedidos, conversaciones, tareas, automatizaciones, reportes) y un módulo de coordinación de IA. Sin microservicios en fase 1. Motivo: un equipo chico, menos operación, refactorizable a servicios si hace falta.
- **Una base relacional** con `organization_id` en todas las tablas de negocio y aislamiento reforzado en la base (p. ej. row-level security) además del control en la aplicación.
- **Cola de trabajos y programador** para acciones programadas, recordatorios, reintentos y procesamiento de webhooks.
- **Panel web** para el propietario y el personal (configuración, bandeja, reservas, pedidos, reportes). Responsive; sin app nativa.

### 6.2 Asistente e IA

- La IA **interpreta y decide qué herramienta usar**; las herramientas son **servicios de dominio deterministas** que validan permisos, disponibilidad, horarios e importes antes de ejecutar. El modelo nunca escribe en la base directamente.
- **Nivel de autonomía por organización y por operación** (p. ej. "crear reserva: autónomo restringido", "cancelar pedido: supervisado"), evaluado fuera del modelo.
- **Capa de abstracción de proveedor de IA** para cumplir el principio de independencia de proveedores: el dominio habla con una interfaz interna, no con el SDK de un proveedor.
- Un único asistente con herramientas por módulo. La visión de "agentes especializados" se modela como conjuntos de herramientas e instrucciones por contexto, no como servicios separados.
- Registro de cada llamada a modelo y herramienta (entrada resumida, resultado, costo, latencia), idempotencia en herramientas con efectos, límite de pasos por conversación y presupuesto por organización.

### 6.3 Candidatos a evaluar en los ADR

| Decisión | Candidatos | Criterio dominante |
| :- | :- | :- |
| Lenguaje y framework | TypeScript full-stack (Node + React/Next.js) · Python (FastAPI) + React | Productividad del equipo disponible. Si desarrollás vos, TypeScript aprovecha tu experiencia en React/Next.js. |
| Base de datos | PostgreSQL | Relacional, RLS, madurez. Pocas alternativas razonables. |
| Modelos de IA | Anthropic, OpenAI, Google y modelos abiertos | Calidad en uso de herramientas en español, costo por conversación, latencia. Se decide con un set de evaluación propio, no por preferencia. |
| Canal | WhatsApp Business Platform (Cloud API directo o vía BSP) · chat web propio | Costo por mensaje, tiempos de alta, dependencia del intermediario. |
| Hosting | PaaS administrado · cloud mayor (AWS/GCP/Azure) | Costo, simplicidad operativa, ubicación de datos. |

Los precios y condiciones de proveedores (modelos, WhatsApp, hosting) se verifican con fuentes oficiales al redactar cada ADR, con fecha. Este plan no cita cifras a propósito.

## 7. Seguridad, privacidad y calidad

### 7.1 Riesgos principales para el threat model inicial

| Riesgo | Control previsto |
| :- | :- |
| Fuga de datos entre organizaciones | `organization_id` obligatorio, RLS, pruebas automáticas de aislamiento en cada módulo |
| Prompt injection desde mensajes de clientes | Mensajes de clientes como contenido no confiable; permisos y validaciones fuera del modelo; herramientas limitadas por rol del interlocutor |
| Abuso de herramientas o costos descontrolados | Límites de consumo por organización, límite de pasos, rate limiting por cliente final, suspensión inmediata |
| IA que afirma haber hecho algo que no hizo | Las confirmaciones al cliente salen del resultado real de la herramienta, no del texto del modelo |
| Datos personales (Ley 25.326 de Argentina) | Minimización, consentimiento, política de retención, exportación y borrado; revisar con asesoría legal las obligaciones vigentes (registro de bases, transferencia internacional si el hosting o el modelo están fuera del país) |
| Webhooks falsificados | Verificación de firma del proveedor del canal |
| Secretos y credenciales | Gestor de secretos, nunca en repo ni en logs |

### 7.2 Calidad

- Pruebas unitarias y de integración por módulo; E2E de los flujos de reserva y pedido.
- **Set de evaluación de IA** desde M1: conversaciones de ejemplo por rubro (normales, ambiguas, fuera de alcance, manipulación, datos faltantes) con resultados esperados, corrido en cada cambio de prompt, herramienta o modelo.
- `qa-engineer` y `security-engineer` validan cada épica antes de cerrarla; sus objeciones bloqueantes aplican según `CLAUDE.md`.

## 8. Esfuerzo estimado

Estimación muy gruesa, para orientar, no para comprometer.

**Supuestos:** el código lo escriben los agentes de Claude Code y el propietario revisa y aprueba (P4); el propietario dedica tiempo regular a revisar PR y responder preguntas; sin pagos online (P3); un canal, WhatsApp (P2). Con este modelo, el ritmo depende sobre todo de la velocidad de revisión y aprobación, no de la escritura de código.

| Hito | Rango |
| :- | :- |
| M0 — Definición | 2 a 4 semanas |
| M1 — Núcleo | 6 a 10 semanas |
| M2 — Reservas y clientes (corte piloto) | 5 a 8 semanas |
| M3 — Resto del MVP | 6 a 10 semanas |
| M4 — Piloto | 4 a 8 semanas (solapable con M3) |

Total hasta el corte piloto: aproximadamente 3 a 5 meses. MVP completo: aproximadamente 5 a 8 meses. Los mayores factores de variación son el tiempo que el propietario puede dedicar a revisar y decidir, el alta de WhatsApp en Meta y cuánto cambian los requisitos con los pilotos. Si la revisión es diaria, los rangos pueden acortarse; si es semanal, se alargan.

## 9. Backlog propuesto

Formato: épicas (`EP-nn`) con historias (`US-nnn`). Prioridad: **P0** corte piloto, **P1** resto del MVP, **P2** deseable si sobra capacidad. Las tareas técnicas de cada historia se desglosan al pasarla a "Ready", no ahora, para no generar backlog que después se descarta.

### M0 — Definición

**EP-01 Descubrimiento y validación** (P0)
- US-001 Definir con la pizzería y la estética el alcance, las reglas y el período del piloto (P0)
- US-002 Entrevistar a los pilotos: cómo atienden hoy, volumen, canales, dolores (P0)
- US-003 Requisitos detallados del corte piloto (`REQ-*` de reservas, clientes, bandeja, conocimiento) (P0)
- US-004 Definir precio objetivo y costo máximo por negocio para H5 (P1)
- US-005 Sumar 1 o 2 negocios piloto externos antes de decidir la fase 2 (P1)
- US-006 Alta en WhatsApp Business Platform y verificación de los dos negocios piloto (P0)
- US-007 Definir el presupuesto mensual de IA e infraestructura para el piloto (P0, bloquea US-011)

**EP-02 Arquitectura y decisiones técnicas** (P0)
- US-010 ADR-0001 stack de aplicación y forma de la solución (P0)
- US-011 ADR-0002 proveedor y estrategia de modelos de IA, con set de evaluación inicial (P0)
- US-012 ADR-0003 canal WhatsApp: Cloud API directo vs BSP (P0)
- US-013 ADR-0004 hosting, ubicación de datos y entornos (P0)
- US-014 Modelo de dominio y datos del núcleo multi-tenant (P0)
- US-015 Contrato de herramientas del asistente (formato, validación, idempotencia, auditoría) (P0)

**EP-03 Seguridad y privacidad base** (P0)
- US-020 Threat model inicial de la plataforma y del asistente (P0)
- US-021 Revisión de obligaciones de datos personales en Argentina y política de privacidad/retención (P0)
- US-022 Estrategia de QA y set de evaluación de IA (P0)

### M1 — Núcleo

**EP-04 Organizaciones, usuarios y permisos** (P0)
- US-030 Como propietario, me registro y creo mi organización (P0)
- US-031 Como propietario, creo sucursales con horario y zona horaria (P0)
- US-032 Como propietario, invito personal y asigno roles (propietario, administrador, empleado) (P0)
- US-033 Aislamiento verificado entre organizaciones en cada módulo (P0)
- US-034 Auditoría de acciones de usuarios y del asistente (P0)

**EP-05 Núcleo del asistente** (P0)
- US-040 Como cliente final, converso con el asistente y recibo respuestas con la información del negocio (P0)
- US-041 Registro de herramientas con permisos por rol del interlocutor (P0)
- US-042 Niveles de autonomía por operación, configurables por el propietario (P0)
- US-043 Acciones supervisadas: el asistente prepara la acción y un humano aprueba o rechaza (P0)
- US-044 Límites de consumo por organización y suspensión inmediata del asistente (P0)
- US-045 Derivación a humano por pedido del cliente, baja confianza o regla (P0)
- US-046 Abstracción de proveedor de IA y registro de costo por llamada (P0)

**EP-06 Canales** (P0)
- US-050 Canal WhatsApp: recibir y enviar mensajes, con verificación de webhooks (P0)
- US-051 Chat web embebible para pruebas y para negocios sin WhatsApp (P1)
- US-052 Plantillas de mensajes aprobadas por Meta para notificaciones fuera de la ventana de conversación (P0)

**EP-07 Bandeja de conversaciones** (P0)
- US-060 Como empleado, veo las conversaciones activas y su estado (P0)
- US-061 Como empleado, tomo el control de una conversación y se la devuelvo al asistente (P0)
- US-062 Notas internas y etiquetas en conversaciones (P1)
- US-063 Notificación al personal cuando hay una derivación pendiente (P0)

### M2 — Reservas, clientes y conocimiento

**EP-08 Clientes** (P0)
- US-070 Ficha de cliente creada o vinculada automáticamente desde la conversación (P0)
- US-071 Historial del cliente: conversaciones, reservas, pedidos (P0)
- US-072 Consentimiento, exportación y borrado de datos del cliente (P0)

**EP-09 Conocimiento del negocio** (P0)
- US-080 Como propietario, cargo información del negocio (horarios, ubicación, servicios/menú, políticas, preguntas frecuentes) (P0)
- US-081 El asistente responde solo con información cargada y reconoce cuando no sabe (P0)
- US-082 Carga de documentos (PDF, texto) como fuente de conocimiento (P2)

**EP-10 Turnos y reservas** (P0)
- US-090 Como propietario, configuro recursos reservables (mesas, profesionales, boxes), servicios y duraciones (P0)
- US-091 Cálculo determinista de disponibilidad con horarios, excepciones y feriados (P0)
- US-092 Como cliente, reservo un turno o mesa por conversación (P0)
- US-093 Como cliente, modifico o cancelo mi reserva (P0)
- US-094 Como empleado, gestiono reservas desde una agenda visual (P0)
- US-095 Prevención de doble reserva bajo concurrencia (P0)
- US-096 Confirmación y recordatorio automáticos de reservas (P0)
- US-097 Lista de espera (P2)

**EP-11 Onboarding** (P0)
- US-100 Plantilla de rubro gastronomía (P0)
- US-101 Plantilla de rubro turnos (P0)
- US-102 Entrevista de configuración asistida por IA (P1)

### M3 — Resto del MVP

**EP-12 Pedidos y ventas** (P1)
- US-110 Como propietario, cargo el catálogo o menú con precios y disponibilidad (P1)
- US-111 Como cliente, armo un pedido por conversación para retiro o envío (P1)
- US-112 Cálculo determinista de totales, recargos y zonas de envío (P1)
- US-113 Estados del pedido y aviso al cliente en cada cambio (P1)
- US-114 Como empleado, gestiono pedidos en un tablero (P1)

**EP-13 Automatizaciones y acciones programadas** (P1)
- US-120 Motor de acciones programadas con reintentos e idempotencia (P1)
- US-121 Biblioteca de automatizaciones predefinidas activables (P1)
- US-122 Historial y simulación de una automatización antes de activarla (P2)

**EP-14 Tareas y delegación** (P1)
- US-130 Crear tareas y asignarlas a personas o al asistente (P1)
- US-131 Seguimiento, vencimientos y recordatorios de tareas (P1)
- US-132 El asistente crea tareas a partir de conversaciones (p. ej. reclamo) (P1)

**EP-15 Reportes y análisis** (P1)
- US-140 Panel con indicadores del negocio (reservas, pedidos, conversaciones, derivaciones) (P1)
- US-141 Panel de impacto del asistente (conversaciones resueltas, horas estimadas ahorradas, costo) (P1)
- US-142 Consultas en lenguaje natural sobre los datos del negocio (P2)

### Transversal y M4

**EP-16 Plataforma y operación** (P0)
- US-150 Entornos (desarrollo, staging, producción) y despliegue automatizado (P0)
- US-151 Observabilidad: logs sin datos sensibles, métricas, trazas de conversaciones y alertas (P0)
- US-152 Backups y procedimiento de restauración probado (P0)
- US-153 Medición de consumo por organización (base para billing futuro) (P0)

**EP-17 Calidad y evaluación de IA** (P0)
- US-160 Harness de evaluación de conversaciones en CI (P0)
- US-161 Pruebas E2E de reserva y derivación (P0)
- US-162 Pruebas E2E de pedidos (P1)

**EP-18 Piloto** (P0)
- US-170 Onboarding acompañado de cada piloto (P0)
- US-171 Seguimiento semanal de métricas H1–H5 (P0)
- US-172 Informe de resultados y recomendación de fase 2 (P0)

## 10. Estructura del GitHub Project

Project creado el 2026-12-10: [AI Assistant — MVP fase 1](https://github.com/users/thebeardydeveloper/projects/5), a nivel de usuario y vinculado al repositorio, con estructura tipo Jira/Trello. Issues #3 a #96 del repositorio. El hito se lleva con el campo Milestone nativo.

- **Ítems:** cada épica e historia es un issue del repositorio. Las historias se vinculan a su épica como sub-issues. Las tareas técnicas se crean como sub-issues de la historia cuando pasa a Ready.
- **Labels:** `tipo:épica`, `tipo:historia`, `tipo:tarea`, `tipo:bug`, `tipo:spike`; `área:producto`, `área:requisitos`, `área:arquitectura`, `área:seguridad`, `área:desarrollo`, `área:qa`; `rubro:común`, `rubro:gastronomía`, `rubro:turnos`.
- **Milestones del repo:** M0 a M4.
- **Campos del Project:**
  - Status (columnas del tablero, definidas por el propietario, DEC-0004): **To Do · In Progress · Done · Review · Approved**. Reemplaza al campo Estado que proponía la versión aprobada en DEC-0003 (Backlog · Refinamiento · Ready · En curso · En revisión · QA / Security · Hecho · Bloqueado).
  - Prioridad: P0 · P1 · P2
  - Tamaño: XS · S · M · L · XL
  - Hito: M0 · M1 · M2 · M3 · M4
  - Épica (texto o vínculo padre)
- **Vistas:** Tablero por estado (tipo Trello), Backlog en tabla agrupado por épica y ordenado por prioridad, Roadmap por hito.
- **Quién mueve cada columna (DEC-0004):**
  - Claude (coordinador y agentes) solo mueve tickets entre **To Do**, **In Progress** y **Done**.
  - **Review** y **Approved** son exclusivas del propietario. Claude nunca mueve un ticket a esas columnas ni lo saca de ellas.
  - Un ticket pasa a **Done** cuando cumple la Definition of Done y su PR o entregable está listo para revisión del propietario. Done no significa aprobado: la aprobación la expresa el propietario al moverlo a Approved.
  - Si un ticket que está en Review o Approved necesita más trabajo, Claude no lo mueve: avisa al propietario y él decide.
- **Definition of Ready:** criterios de aceptación escritos, dependencias identificadas, requisito o ADR aprobado si aplica.
- **Definition of Done:** criterios de aceptación cumplidos, pruebas ejecutadas con evidencia, veredicto de QA (y de Security si toca datos, permisos, IA o integraciones), documentación actualizada.

## 11. Próximos pasos

1. El propietario responde P7, da un rango para P5 (o lo deja como tarea de M0, US-007) y aprueba el plan (con o sin cambios).
2. Con el plan aprobado: crear el GitHub Project, labels, milestones y los issues de §9; registrar la aprobación en `docs/decisions/decision-log.md`.
3. Arrancar M0: EP-01 en paralelo con EP-02 y EP-03.
