# Handoff — Revisión de ADR-0003 (pago de WhatsApp) y ADR-0005 (autenticación del panel)

- **Agente:** software-architect
- **Fecha:** 2026-12-10
- **Solicitud / tarea:** (1) Actualizar ADR-0003 según DEC-0006, DEC-0007 y DEC-0008: cómo paga la plataforma los mensajes de WABAs de clientes, comparación de Solution Partners por modelo de cobro, transición piloto → clientes externos (US-005) y entrada en el historial. (2) Redactar ADR-0005 de autenticación y sesiones del panel (C1, SEC-001). Ambos en estado Propuesto.
- **Entradas consultadas:** `CLAUDE.md`, `docs/governance/working-agreement.md`, `docs/product/vision.md`, `docs/decisions/decision-log.md` (DEC-0001 a DEC-0008), `docs/architecture/adr/ADR-0001-stack-aplicacion.md`, `docs/architecture/adr/ADR-0003-canal-whatsapp.md`, `docs/architecture/adr/ADR-0004-hosting-datos-entornos.md`, `docs/security/2026-12-10-revision-adr-0001.md`, `docs/product/us-007-escenarios-presupuesto.md` §2.4 y §3, `docs/product/plan-mvp-fase-1.md` (backlog), `docs/templates/adr.md`, `docs/templates/handoff.md`. Fuentes externas listadas en cada ADR (consultadas el 2026-12-10).

## Resultado

- **ADR-0003:** se mantiene la integración como Tech Provider directo con Cloud API. El pago pasa a una transición en tres etapas. (1) En el piloto, el propietario paga sus propias WABAs a Meta (`owner_paid`). (2) Antes de US-005, la plataforma usa la línea de crédito de un Solution Partner con **cobro solo por mensaje** mediante una Multi-Partner Solution: Gupshup como primera opción (USD 0,001 por mensaje) e Infobip como segunda. (3) Solution Partner propio queda como evaluación futura. Se agregan `billing_mode` por conexión, límites de gasto por organización fuera del modelo y el descarte de `history` y `smb_app_state_sync` (DEC-0007). El respaldo ante la App Review deja de ser 360dialog.
- **ADR-0005:** Better Auth dentro de la API Fastify, con sesiones de servidor en PostgreSQL (esquema `auth`, rol `app_auth`), solo email y contraseña más TOTP. Membresías, roles, invitaciones y organización activa son propias del módulo `identity`, bajo RLS. La alternativa es una implementación propia (guía de Lucia) si seguridad objeta.

## Hechos

- Solo los Solution Partners tienen línea de crédito; los clientes de un Tech Provider pagan a Meta con su propio medio de pago. Meta califica el proceso de Solution Partner como "lengthy" y no publica requisitos de elegibilidad en las páginas consultadas (Meta Partners overview; WhatsApp Business, Conviértete en socio).
- El Solution Partner es "Bill To Party" y responde por todo el gasto de los negocios que comparten su línea. Dejar de compartirla bloquea todos los mensajes de esa WABA (Meta, Managing credit lines).
- Moneda de la línea: una página de Meta lista AUD, EUR, GBP, IDR, INR y USD; la guía de alta como Solution Partner incluye ARS y aclara que la línea tiene que soportar la moneda. Hay que confirmarlo con el partner.
- Multi-Partner Solution: los clientes dados de alta con el `solution_id` comparten la línea del Solution Partner; quien crea la solución define qué app envía; la baja requiere la aceptación del partner; el límite es de 200 clientes nuevos por semana (Meta).
- Precios de lista: Gupshup USD 0,001 por mensaje más la tarifa de Meta al costo (sin fecha de vigencia); Infobip, precio total para Argentina (utility USD 0,035384, marketing USD 0,0858; actualizado el 2026-12-10), sin cargo fijo listado; Twilio USD 0,005 por mensaje entrante o saliente (septiembre de 2026), con envío por la API de Twilio; 360dialog desde USD 300 por mes (descartado por DEC-0008).
- Gupshup documenta que asigna su línea de crédito a los clientes de un Tech Provider dados de alta con un Solution ID conjunto.
- Coexistencia: la sincronización se inicia con `smb_app_data`; Meta pide hacerla dentro de las 24 h o repetir el alta; las suscripciones de webhooks son por app.
- Better Auth: versión corregida 1.7.16 (release de seguridad del 2026-11-03 con 12 avisos); sesiones en base de 7 días por defecto; TOTP y códigos de respaldo; sin MFA obligatoria por rol incluida; invitaciones del plugin de 48 h por defecto. Lucia v3 está deprecada.
- Clerk: MFA solo desde Pro (USD 25 por mes), datos en EE. UU. Auth0: sin MFA en el plan gratis; B2B Essentials USD 150 por mes por 500 MAU. WorkOS: gratis hasta 1M MAU con MFA. Supabase: Pro desde USD 25, atado a su propia base.

## Supuestos

- Con línea compartida, la tarifa de Meta es la misma que paga el negocio directo — impacto si es falso: cambia la comparación de costos — reversible: sí.
- El recargo de Gupshup se aplica en ambos sentidos (rango USD 12–25 por mes) — impacto si es falso: el costo baja a la mitad — reversible: sí.
- Un Solution Partner va a pedir prepago o garantía en USD — impacto: capital de trabajo e impuestos — reversible: sí.
- Ser Solution Partner propio no es viable a corto plazo para una empresa nueva (inferencia, no verificada con Meta) — impacto si es falso: la etapa 3 se adelanta — reversible: sí.
- Menos de 50 usuarios de panel hasta US-005 — impacto: ninguno para la decisión — reversible: sí.
- Better Auth probablemente guarda el token de sesión en claro — impacto: riesgo ante un dump de base — reversible: sí (hook o alternativa B).

## Propuestas (requieren aprobación)

- ADR-0003: transición P1 → P3 → P2 (evaluación). Motivo: DEC-0006 sin depender de que Meta acepte a la plataforma como Solution Partner, sin recargos en el piloto y sin cargo fijo por número (DEC-0008). Alternativas: P2 inmediato (inviable a corto plazo), P4 Twilio (recargo ~5 veces mayor, API propia, coexistencia no documentada), P6 tarjeta de la plataforma en la WABA del cliente (no oficial).
- ADR-0003: ocho criterios de aceptación del Solution Partner, `billing_mode` con gate determinista en el alta y límites de gasto por organización (regla 12).
- ADR-0003: los pilotos siguen en `owner_paid` después de la etapa 2; la línea del partner se valida con una WABA de prueba.
- ADR-0005: Better Auth con plugins mínimos; membresías, invitaciones y organización activa propias; esquema `auth` con rol `app_auth`; MFA `optional` → `required_for_owner_admin` antes de US-005. Alternativas: B propia, C Clerk, D Auth0, E WorkOS, F Supabase.

## Decisiones vigentes aplicadas

- DEC-0003, DEC-0005, DEC-0006, DEC-0007 y DEC-0008 (`docs/decisions/decision-log.md`).
- ADR-0001 (propuesto) y condiciones C1, C2, C3, C5, C6 y C7 de la revisión de seguridad.
- ADR-0004 (propuesto) para la región y los secretos.

## Artefactos creados o modificados

- `docs/architecture/adr/ADR-0003-canal-whatsapp.md` — revisado: hechos de línea de crédito y partners, alternativas de pago P1–P7, comparación de candidatos, transición en tres etapas, reglas 7, 8, 11 y 12, modelo de datos (`billing_mode`, `messaging_allowances`, `platform.messaging_price_versions`), entrada en el historial, preguntas Q1–Q4 y referencias.
- `docs/architecture/adr/ADR-0005-autenticacion-panel.md` — nuevo.
- `docs/handoffs/2026-12-10-adr-0003-0005-software-architect.md` — este handoff.

## Evidencia

Revisión documental y consultas web a fuentes oficiales (Meta, Better Auth, proveedores) y a terceros identificados como tales, el 2026-12-10. No se ejecutó código ni pruebas: no hay código de producto. No hubo contacto comercial con ningún proveedor.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| ARQ-01 | Alta | Con DEC-0006, la plataforma responde ante el partner por todo lo que envía cada cliente. Una cuenta comprometida, un prompt injection o un error del asistente generan costo directo | `security-engineer` revisa la regla 12 de ADR-0003 (límites y bloqueo fuera del modelo) |
| ARQ-02 | Media | No se verificó que algún Solution Partner permita enviar por Cloud API con nuestra app dentro de una Multi-Partner Solution. Si ninguno lo permite, hay que reescribir el adaptador contra la API del partner | Ponerlo como primera pregunta en la cotización |
| ARQ-03 | Media | Meta exige sincronizar en 24 h tras el alta en coexistencia. Si la llamada es obligatoria, la plataforma recibe historial y contactos que DEC-0007 no quiere | Spike de M1; descarte en el borde ya diseñado |
| ARQ-04 | Media | Moneda de la línea de crédito: las páginas de Meta se contradicen sobre ARS | Confirmar con el partner antes de crear WABAs de clientes externos |
| ARQ-05 | Media | Better Auth tuvo muchos avisos de seguridad en 2026 y probablemente guarda el token de sesión en claro | `security-engineer` decide si se acepta con las mitigaciones o se pasa a la alternativa B |
| ARQ-06 | Baja | El acceso del Solution Partner a los activos de WhatsApp del cliente es un tratamiento de datos de un tercero | US-021: DPA e informarlo en la política de privacidad |
| ARQ-07 | Baja | Hace falta un proveedor de email transaccional no decidido | Q3 de ADR-0005; propuesta en US-150 |

## Pendientes y preguntas para el propietario

1. **ADR-0003 Q1:** ¿aprobás la transición en tres etapas, con Gupshup como primera opción e Infobip como segunda para la línea de crédito? Implica pedir cotización formal y firmar antes de US-005.
2. **ADR-0005 Q2:** ¿confirmás MFA opcional en el piloto y obligatoria para propietario y administrador antes de US-005?
3. **ADR-0003 Q3:** cuando un cliente agota los mensajes incluidos, ¿se cobra excedente, se bloquea marketing o las dos cosas? (va a US-004).
4. **ADR-0003 Q4:** ¿tenés cómo pagar en USD a un proveedor del exterior y lo vas a consultar con tu contador?
5. **ADR-0003 Q2:** ¿los pilotos siguen en `owner_paid` después de la etapa 2? Recomendación: sí.
6. **ADR-0005 Q1, Q3 y Q4:** aprobación de Better Auth; proveedor de email transaccional; duración de sesiones (7 días deslizante, 30 días máximo).

## Siguiente paso recomendado

1. `security-engineer`: revisión preventiva de ADR-0005 (condición C1, obligatoria antes de US-030 y US-032) y de los cambios de ADR-0003 (reglas 8, 11 y 12, acceso del partner, system user token). Necesita este handoff y los dos ADR.
2. `product-owner`: incorporar a US-004 la tarifa de Meta pagada por la plataforma más el recargo del partner, y la política de excedentes (Q3).
3. Propietario o coordinador: pedir cotización a Gupshup e Infobip con los ocho criterios de la etapa 2 de ADR-0003, sin compartir datos de clientes.
4. `development-engineer` (cuando haya aprobación): sumar al spike de M1 (a) la llamada a `smb_app_data` con el número de prueba, (b) el SQL generado por Better Auth en el esquema `auth` con el rol `app_auth`, y (c) si Better Auth guarda el token de sesión con hash.
5. `qa-engineer`: puntos de verificación. ADR-0003: un webhook `history` o `smb_app_state_sync` sintético no genera filas ni jobs; un alta de una organización no piloto sin `solution_id` no se activa; envíos concurrentes no superan `hard_cap`. ADR-0005: las pruebas de la sección "Seguridad" (aislamiento A/B, revocación, baja de membresía, `Origin`, invitaciones, MFA obligatoria, contexto no fijable por la request).
