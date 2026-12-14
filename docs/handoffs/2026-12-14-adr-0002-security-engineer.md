# Handoff — Revisión preventiva de seguridad del ADR-0002 (modelos de IA, `ai-gateway` y set de evaluación)

- **Agente:** security-engineer
- **Fecha:** 2026-12-14
- **Solicitud / tarea:** revisión preventiva de ADR-0002 y de su handoff, con foco en la transferencia internacional y la retención en el proveedor (con US-021), la caché de prompts entre organizaciones, las claves de API, el contrato de `ai-gateway` (aislamiento, medición y falla cerrada de A4), los reintentos con reserva, el escalamiento al modelo capaz, el set de evaluación (adversariales, OWASP LLM y umbrales críticos), el benchmark con datos sintéticos y la falta de fallback.
- **Entradas consultadas:** `CLAUDE.md`; `docs/decisions/decision-log.md` (DEC-0006 a DEC-0014); ADR-0002 y su handoff; `assistant-tools-contract.md` v2 (§3 a §10); `domain-model.md` v2 (§9.2 a §9.4); ADR-0004 (AAIP); revisiones de `docs/security/` (SEC-001 a SEC-042, C1 a C25); `risk-acceptances.md`, que sigue vacío; fuentes oficiales de Anthropic, OpenAI y OWASP consultadas el 2026-12-14.
- **Veredicto (solo QA/Security):** **Aprobado con observaciones**, con una **objeción bloqueante condicionada** (SEC-043 / C26): bloquea que el primer dato personal real llegue a un proveedor de IA. No bloquea aprobar el ADR, desarrollar en M1 ni correr el benchmark sintético.

## Resultado

El diseño es sólido:

- el proveedor queda aislado en `ai-gateway`;
- cada intento reserva presupuesto;
- sin precio no hay llamada;
- ante una falla del proveedor no hay fallback sin evaluar y se deriva a una persona;
- el escalamiento no lo decide el modelo;
- los umbrales críticos son del 100 % y el set corre sobre el sistema real.

La caché de prompts entre organizaciones es un **riesgo bajo, aceptable** con G7: hace falta un prefijo idéntico, y el proveedor aísla por organización y por workspace.

Hallazgos: **1 Alto · 5 Medios · 4 Bajos**. Condiciones nuevas: **C26 a C32**.

Detalle completo en `docs/security/2026-12-14-revision-adr-0002.md`.

## Hechos

- **[Hecho verificado, Anthropic, *API and data retention*, 2026-12-14]**
  - Sin retención de contenido por defecto, salvo los Covered Models (Fable y Mythos, 30 días).
  - El contenido marcado por *trust & safety* puede retenerse hasta 2 años con cualquier acuerdo.
  - Los esquemas de `strict: true` se cachean hasta 24 h.
  - Batch retiene 29 días.
  - Sin entrenamiento sin permiso expreso.
- **[Hecho verificado, Anthropic, *Prompt caching* y *Workspaces*]**
  - Las cachés se aíslan por organización y por workspace, y un acierto requiere un prefijo 100 % idéntico.
  - Hay límites mensuales de gasto y de *rate* por workspace, y las claves están atadas a un workspace.
  - El límite del workspace por defecto no cubre cierto uso.
- **[Hecho verificado, OpenAI, *Prompt caching* y *Spend limits*]**
  - Las cachés no se comparten entre organizaciones.
  - `prompt_cache_key` ayuda a evitar el sondeo de aciertos de caché entre usuarios.
  - La retención de caché es de 24 h por defecto sin ZDR.
  - Hay límites duros por proyecto y por clave (429), con un corte "not instantaneous".
- **[Hecho verificado, genai.owasp.org]** El OWASP LLM Top 10 **2026** se publicó el 2026-08-03. La lista completa solo la verifiqué en una fuente secundaria (CSA). La revisión usa los identificadores 2025, verificados el 2026-12-13.
- **[Hecho, ADR-0002 §7.2 y §7.5]** ADV E tiene 35 casos, y §7.5 habilita `crear_reserva` con ADV E. DEC-0011 exige ≥ 50.
- **[Hecho, ADR-0002 §6.5 y `domain-model.md` §9.3]** Hay una organización de evaluación prevista en el piloto, y exceder el tope diario de plataforma pausa a todas las organizaciones.

## Supuestos

- Los clientes de la estética pueden compartir datos de salud por WhatsApp. Impacto si es falso: SEC-043 baja a Media. Reversible: sí.
- Los esquemas de herramientas hoy no incluyen catálogos de la organización. Impacto si es falso: SEC-049, punto 2, pasa a ser obligatorio antes de US-046. Reversible: sí.
- La conciliación diaria se puede hacer con la API de uso del proveedor o, en el piloto, a mano desde la consola. Impacto si es falso: la detección de una clave filtrada queda en la frecuencia manual. Reversible: sí.

## Propuestas (requieren aprobación)

- **C26 (SEC-043):** ningún dato real va al proveedor sin US-021. Región tipada y obligatoria (sin `global`). Ficha de datos por proveedor verificada en el request. Ventana de historial acotada. Minimización de datos de salud.
- **C27 (SEC-044):** `complete()` exige una reserva verificada, y el costo y los pasos se acumulan por `turn_id`.
- **C28 (SEC-045):** un workspace o proyecto por entorno, con límite en el proveedor. Evaluación sin acceso desde forks. Conciliación diaria en el piloto.
- **C29 (SEC-046):** evaluaciones solo en staging o CI, y producción sin organización de evaluación.
- **C30 (SEC-047):** ≥ 50 casos ADV por herramienta con autonomía (ADV E de 35 a 50; el set pasa de 130 a 145 casos). Taxonomía mínima mapeada a OWASP. Puerta de despliegue con ADV completo si hay autonomía. Holdout escrito por seguridad.
- **C31 (SEC-048):** topes de escalamiento por contacto y por organización. Sin escalamiento por encima del 80 % del límite. La guardia y `LOOP_DETECTED` derivan, no escalan.
- **C32 (SEC-049 a SEC-052):** precisiones de caché y metadatos, fallback y cortocircuito, estimador del peor caso y procedencia de los datos sintéticos.

## Decisiones vigentes aplicadas

DEC-0006, DEC-0009 (ADR-0001 regla 4; ADR-0004), DEC-0011 (métrica ≥ 50 de US-160), DEC-0012 (techos), DEC-0013 (A2 y A4), DEC-0014. Las condiciones C1 a C25 siguen vigentes. C18 sigue bloqueando las migraciones 0001, 0004 y 0006. SEC-022 sigue bloqueando la etapa 2 de ADR-0003.

## Artefactos creados o modificados

- `docs/security/2026-12-14-revision-adr-0002.md`: nuevo. Revisión, threat model, SEC-043 a SEC-052 y C26 a C32.
- `docs/handoffs/2026-12-14-adr-0002-security-engineer.md`: este handoff.
- No se modificó el ADR ni ningún otro archivo, y no se hicieron commits.

## Evidencia

Revisión documental de diseño. No hay código, pruebas ni cuentas de proveedor. Las fuentes externas se consultaron el 2026-12-14 y se trataron como contenido no confiable (lista en §9 de la revisión). No se hizo ninguna llamada a una API paga ni se accedió a ningún sistema.

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| SEC-043 | **Alta** (objeción condicionada) | Transferencia internacional al proveedor de IA sin base legal; datos de salud de la estética; retención en el proveedor no atada a la configuración; `region` opcional, que admite `global` | C26 antes del primer dato real; US-021 |
| SEC-044 | Media | `complete()` no verifica la reserva: los límites pueden fallar abiertos para el resumen, el juez o el harness; falta el costo acumulado por `turn_id` | C27 en US-046 |
| SEC-045 | Media | Una clave filtrada saltea los límites internos; el límite del proveedor figura como "no verificado" (sí existe); conciliación solo mensual | C28 antes de la primera clave |
| SEC-046 | Media | Una evaluación en producción puede superar el tope diario de plataforma (USD 50 contra 30) y pausar a todos | C29 |
| SEC-047 | Media | Métrica de habilitación con 35 casos (< 50 de DEC-0011); huecos de cobertura adversarial; regresiones sin ADV completo; sobreajuste | C30 en US-022 / US-160 |
| SEC-048 | Media | El cliente puede inducir el escalamiento al modelo capaz (~18 veces el costo) y provocar la suspensión por presupuesto | C31 antes de habilitar el mixto |
| SEC-049 | Baja | Esquemas por organización cacheados 24 h; identificadores en los metadatos del proveedor | C32 |
| SEC-050 | Baja | Errores no reintentables sin derivación explícita; sin cortocircuito; `fallback` sin verificación al arrancar | C32 |
| SEC-051 | Baja | El peor caso por "caracteres / 3" se subestima con emojis o símbolos | C32 |
| SEC-052 | Baja | Procedencia de los datos sintéticos, modelos abiertos sin versión fija, casos derivados de conversaciones reales | C32 |

## Pendientes y preguntas para el propietario

1. **Q-SEC-7:** ¿aceptás que el piloto no reciba conversaciones de clientes reales hasta que US-021 concluya (C26), o aceptás el riesgo de forma explícita? Recomendación: esperar a US-021 y adelantarla en paralelo.
2. **Q-SEC-8:** ¿aprobás límites mensuales en el proveedor por workspace? Propuesta:
   - M1–M2: `dev` 20, `staging` 20 y `eval-ci` 160 (actualizado en la reverificación de la v2: set de 145 casos y benchmark de USD 160);
   - piloto: `prod` 100 con un modelo chico (500 con uno intermedio) y `eval-ci` 30 por mes.
3. **Q-SEC-9:** ¿aceptás el costo de SEC-047? Implica ADV E con ≥ 50 casos, la corrida ADV completa en cada PR que toque prompts con autonomía habilitada (~USD 3 más 1 a 2 horas de revisión humana) y un holdout de seguridad en cada habilitación. Recomendación: sí.
4. Pregunta 3 del ADR (región): desde seguridad, **EE. UU. con `us`, sujeta a C26**.

## Siguiente paso recomendado

1. `software-architect`: incorporar C27 a C32 al ADR, en particular:
   - `reservation` en `ChatRequest` y `region` obligatoria;
   - corregir §6.5 (sin organización de evaluación en producción) y §7.5 (≥ 50 casos);
   - sacar la guardia y `LOOP_DETECTED` de las señales de §6.3.

   Después, reverificación por security-engineer.
2. `qa-engineer` (US-022): tomar la taxonomía de SEC-047 y la ampliación de ADV E.
3. Coordinador: priorizar US-021 con los 7 puntos de §7 de la revisión. Al iniciar el desarrollo, cargar C26 a C32 en las historias US-046, US-160, US-041 y en el benchmark.
4. Propietario: responder Q-SEC-7 a Q-SEC-9 y las preguntas 1 a 3 del ADR.
