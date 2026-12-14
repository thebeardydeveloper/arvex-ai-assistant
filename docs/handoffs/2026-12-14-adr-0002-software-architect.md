# Handoff — ADR-0002: modelos de IA, contrato de `ai-gateway` y set de evaluación

- **Agente:** software-architect
- **Fecha:** 2026-12-14
- **Solicitud / tarea:** escribir el ADR-0002 (US-011, issue #13) en estado Propuesto: comparar proveedores con precios verificados, definir la estrategia (el más barato que pase el set; mixta solo si se justifica), el contrato neutral de `ai-gateway`, el costo por conversación y por mes contra DEC-0012, y el diseño del set de evaluación sintético (≥ 30 casos por rubro), sin ejecutar llamadas pagas.
- **Entradas consultadas:** `CLAUDE.md`, `docs/decisions/decision-log.md` (DEC-0006 a DEC-0014), `docs/product/us-007-escenarios-presupuesto.md`, `docs/architecture/assistant-tools-contract.md` (v2), `docs/architecture/domain-model.md` (§9.2–§9.4), ADR-0001, ADR-0004, `docs/security/` (revisiones de ADR-0001, ADR-0005/0003 y US-014/015), issues #13 y #21 (vía web), y fuentes oficiales de precios y datos de Anthropic, OpenAI, Google, Mistral y Together (consultadas el 2026-12-14).

## Resultado

ADR-0002 propone **aprobar la regla de decisión, el contrato de `ai-gateway`, el set de evaluación (130 casos sintéticos) y un benchmark escalonado de hasta USD 150**. El modelo de producción no se elige ahora: sale del benchmark y lo aprueba el propietario antes del piloto. Para desarrollar en M1, el modelo provisorio es **Claude Haiku 5.5** (`inference_geo: us`). Costos: ~USD 0,007 por conversación con un modelo chico (Haiku 5.5 o GPT-6 Luna, mismo precio) y ~0,13 con un intermedio (Sonnet 5.5 o GPT-6.2 Sol). Con volumen alto, solo entran en el techo de USD 1.000 los modelos chicos o intermedios bajos (≤ USD 0,06 por conversación con margen). Sin fallback entre proveedores en el piloto.

## Hechos

- Precios vigentes al 2026-12-14, por millón de tokens: Haiku 5.5 0,10/0,01/0,50 (entrada/caché/salida); Sonnet 5.5 2/0,10/10; Opus 5.5 4/0,20/20; `gpt-6-luna` 0,10/0,01/0,50; `gpt-6.1-terra` 1/0,05/5; Gemini 3.5 Flash-Lite 0,30/0,03/2,50; Gemini 3.8 Flash duplica su precio el 2027-01-01 (pasa a 1,50/0,15/7,50); Mistral Small 4 0,15/–/0,60; GLM-5.3-Flash en Together 0,15/0,03/0,50. Fuentes y enlaces en ADR §13.
- Anthropic: inferencia `global` o `us` (+10 %), almacenamiento solo en `us`, sin UE; sin entrenamiento con datos de la API; contenido marcado retenido hasta 2 años; el tokenizador de los modelos 4.7 y posteriores genera ~30 % más tokens (ADR §3, [A1], [A2], [A5]).
- Google: el nivel gratuito de Gemini usa los datos para mejorar productos; el pago no ([G1]).
- OpenAI: residencia regional +10 %; monitoreo de abuso por hasta 30 días ([O1], [O2], este último por búsqueda).
- Mistral tiene un endpoint en la UE, que es un destino adecuado según la AAIP ([M3], por búsqueda).

## Supuestos

- Forma de conversación de US-007 (12 llamadas; 84k tokens de caché, 24k sin caché y 6k de salida), aplicada igual a todos los proveedores. Impacto si es falso: el costo real puede variar ±50 % (se usa un margen de ×1,5). Reversible: sí; el benchmark mide el costo real.
- Escritura de caché a 1,25 veces la entrada cuando el proveedor no publica otro valor. Impacto: menor. Reversible: sí.
- Gemini, Mistral y Together aceptan un adaptador compatible con OpenAI. Impacto si es falso: un adaptador nativo más para el candidato que lo necesite. Reversible: sí.
- Esfuerzo de los dos adaptadores: 2 a 4 días. Impacto: plazo de M1. Reversible: sí.

## Propuestas (requieren aprobación)

- Regla "el más barato que apruebe el set", con desempate por latencia, condiciones de datos y ciclo de vida (§6.1).
- Modelo provisorio para M1: Haiku 5.5 con `us` (§6.2). Alternativa equivalente en precio: GPT-6 Luna.
- Estrategia mixta solo bajo tres condiciones, con escalamiento determinista y nunca a pedido del modelo (§6.3).
- Sin fallback entre proveedores en el piloto (§6.4).
- Topes de IA provisorios por etapa (§6.5) y costo máximo por turno como parámetro del perfil (reemplaza los USD 0,05 fijos del contrato v2 §9).
- Contrato de `ai-gateway` con las reglas G1 a G13 (§8) y criterios para cambiar de proveedor (§8.5).
- Set de evaluación: 40 casos E, 40 casos P y 50 ADV; 3 repeticiones; críticos al 100 %, funcionales ≥ 90 %, calidad ≥ 4,0 y operativos (§7).
- Benchmark en 3 etapas, hasta USD 150 (§7.6).
- Alternativas descartadas: intermedio sin benchmark, fallback activo, GPU propia, gateway de terceros o SDK multiproveedor, fine-tuning y posponer (§5).

## Decisiones vigentes aplicadas

- DEC-0006, DEC-0009 (ADR-0001 regla 4: solo `ai-gateway` importa SDKs; ADR-0004 Render en Virginia), DEC-0010/0014 (pizzería: consultas y pedido derivado sin total), DEC-0011 (`crear_reserva` supervisada; métrica ADV), DEC-0012 (techos y Q-SEC-5), DEC-0013 (A2 micros, A4 falla cerrada).

## Artefactos creados o modificados

- `docs/architecture/adr/ADR-0002-modelos-ia.md`: nuevo, estado Propuesto (incluye el anexo del set de evaluación, §7).
- `docs/handoffs/2026-12-14-adr-0002-software-architect.md`: este handoff.
- No se modificó ningún otro archivo. El ajuste del contrato de herramientas §9 (costo por turno pasa al perfil) queda pendiente hasta que se apruebe este ADR.

## Evidencia

- Precios y políticas leídos en fuentes oficiales el 2026-12-14 (lista completa en ADR §13). La página de precios de Gemini se leyó hasta el 86 %; OpenAI *Your data*, Google *logs policy* y Mistral (datos y región) se leyeron por resultados de búsqueda, y así quedan marcados.
- **No se ejecutó ninguna llamada a APIs pagas**, ni se instaló nada, ni se hicieron commits.
- Cálculos de costo hechos a mano con la fórmula de §4.1, y verificados contra US-007 (Haiku, Sonnet y Opus coinciden dentro del redondeo).

## Riesgos y hallazgos

| ID | Severidad | Descripción | Acción sugerida |
| :- | :- | :- | :- |
| AR-01 | Alta | Con volumen alto, un modelo intermedio solo (Sonnet 5.5, GPT-6.2 Sol, Gemini 3.8 Flash en 2027) supera el techo de USD 1.000 | Benchmark primero; pregunta 2 al propietario |
| AR-02 | Media | El benchmark (hasta USD 150) entra en el techo de M1–M2 solo si la infraestructura de M1 está en el extremo bajo (~USD 85) | Correr las etapas en meses distintos o mantener solo staging en M1 |
| AR-03 | Media | Transferencia internacional; `inference_geo: global` deja el destino sin determinar (R1) | Usar `us` hasta US-021; revisión de `security-engineer` |
| AR-04 | Media | Caché de prompts compartida entre organizaciones dentro de la cuenta del proveedor (R3) | Regla G7; pedir evaluación a Security |
| AR-05 | Baja | Varios datos sin verificar: SDKs npm de OpenAI, Google y Mistral; compatibilidad OpenAI de Gemini y Mistral; límites de uso; latencias; licencias de pesos abiertos | Verificar al construir los adaptadores y en el benchmark |
| AR-06 | Baja | Gemini 3.8 Flash duplica su precio el 2027-01-01 | Ya considerado en los cálculos; `ai_price_versions` con `valid_from` |

## Pendientes y preguntas para el propietario

1. ¿Autorizás un benchmark de hasta USD 150 dentro del techo de M1–M2, en etapas que se detienen cuando un modelo aprueba? Recomendación: sí.
2. Si ningún modelo chico aprueba y el volumen real es alto, ¿qué prevalece: el techo (estrategia mixta), la calidad (subir el techo a ~USD 1.200) o el alcance (limitar el asistente)? Recomendación: el techo, con la estrategia mixta.
3. Mientras US-021 no concluya, ¿aceptás que la IA procese en EE. UU. con destino fijo (`us`), o exigís la UE (deja afuera a Anthropic y a la Gemini API)? Recomendación: EE. UU. con `us`.

Sigue pendiente, sin repetirse acá: el volumen real de conversaciones (US-007, pregunta 2).

## Siguiente paso recomendado

1. `security-engineer`: revisión preventiva del ADR-0002, con foco en R1 a R8, G7 (caché entre organizaciones), G11 y G12 (claves y niveles gratuitos), y en que el juez de evaluación solo reciba datos sintéticos.
2. `qa-engineer` (US-022): tomar el anexo §7 como insumo de la estrategia de QA y confirmar o ajustar los umbrales.
3. Propietario: decidir las preguntas 1 a 3 y aprobar el ADR.
4. Después de la aprobación: `development-engineer` implementa los adaptadores `anthropic` y `openai_compatible`, el `FakeProviderAdapter` y las reglas G1 a G13 (US-046). US-160 implementa el harness. Puntos de verificación para QA: G3 (cálculo de micros con tabla de casos), G4 y T-25 (sin precio no hay llamada), G6 (N intentos generan N `model_calls` y N reservas), G7 (volcado del prompt sin datos de otra organización en el prefijo compartido), G8 (esquemas por adaptador sin red) y G13 (CI sin llamadas reales).
