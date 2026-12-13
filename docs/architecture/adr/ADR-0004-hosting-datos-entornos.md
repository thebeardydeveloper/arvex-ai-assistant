# ADR-0004 — Hosting, ubicación de datos y entornos

- **Estado:** Aceptado
- **Fecha:** 2026-12-10
- **Autor:** software-architect
- **Aprobación:** propietario, 2026-12-13, DEC-0009 (aprobado tal como está, con las recomendaciones del ADR en sus preguntas abiertas y las condiciones de seguridad vigentes)
- **Requisitos relacionados:** US-013 (hito M0). Implementan: US-150 (entornos y despliegue), US-151 (observabilidad), US-152 (backups y restauración probada). Depende de US-021 (obligaciones de datos personales) para la región definitiva.
- **Decisiones vigentes aplicadas:** DEC-0003 (plan del MVP; estrategia técnica §6 como base, sin stack aprobado), DEC-0005 (WhatsApp por organización).
- **Dependencias con otros ADR:** ADR-0001 (propuesto: imagen única con procesos `api` y `worker`, PostgreSQL 18 con RLS y `btree_gist`, pg-boss), ADR-0003 (propuesto: webhook público de Meta, business tokens cifrados con clave maestra en el gestor de secretos), ADR-0002 (proveedor de IA: define otra transferencia internacional).

> Convención: **[Hecho]** verificado en documento aprobado o fuente citada (consultada el 2026-12-10) · **[Supuesto]** asumido para avanzar · **[Propuesta]** requiere aprobación · **[Pregunta]** decide el propietario.

---

## Contexto

### Qué decide este ADR

Proveedor de hosting de la aplicación y de PostgreSQL, región, gestor de secretos, entornos (dev, staging, prod), backups y PITR, y el costo mensual esperado del piloto. No decide herramientas de observabilidad (US-151), ni el análisis legal (US-021): solo identifica implicancias.

### Requisitos técnicos que el hosting tiene que cumplir

| # | Requisito | Origen |
| :- | :- | :- |
| R1 | **Proceso `worker` persistente** (pg-boss consume jobs y programa recordatorios en forma continua) además del proceso `api` HTTP, desde la misma imagen | ADR-0001, supuesto explícito |
| R2 | **PostgreSQL 18 administrado** con extensión `btree_gist` (constraint de exclusión de reservas, US-095), roles propios (`app_migrator`, `app_runtime` sin `BYPASSRLS`) y RLS | ADR-0001 |
| R3 | **Backups automáticos y PITR**, con restauración probada | US-152 |
| R4 | Endpoint HTTPS público y estable para webhooks de Meta | ADR-0003 |
| R5 | Gestor de secretos por entorno (app secret de Meta, clave maestra de tokens, clave del proveedor de IA, credenciales de base) | ADR-0003, plan §7.1 |
| R6 | Entornos separados dev / staging / prod, despliegue automatizado y migraciones previas al despliegue | US-150 |
| R7 | Costo de infraestructura del piloto dentro de **USD 60–250 por mes** | US-007 §2.5 (supuesto aún no aprobado) |
| R8 | Bajo lock-in: imagen de contenedor estándar y PostgreSQL estándar exportable | Visión §10 (independencia de proveedores, portabilidad) |
| R9 | Operación simple: el código lo escriben agentes y el propietario revisa; no hay un equipo de operaciones | Plan §4 P4 |

### Ubicación de datos y Ley 25.326 (implicancias, no análisis legal)

- **[Hecho, AAIP]** El art. 12 de la Ley 25.326 restringe la transferencia de datos personales a países sin nivel adecuado. Según la AAIP (Disposición 60-E/2016 y Resolución 34/2019), son adecuados: Estados de la UE y del EEE, Reino Unido, Suiza, Guernsey, Jersey, Isla de Man, Islas Feroe, **Canadá (solo sector privado)**, Andorra, Nueva Zelanda, Uruguay e Israel (solo tratamiento automatizado). **Estados Unidos, Brasil y Chile no figuran.**
- **[Hecho, AAIP]** Para países no adecuados, los mecanismos son: consentimiento expreso del titular, cláusulas contractuales modelo (Disposición 60/2016 y Resolución 198/2023), otros contratos presentados a la AAIP dentro de 30 días, o normas corporativas vinculantes.
- **[Hecho]** Ningún proveedor evaluado tiene una región pública de cómputo y base administrada en Argentina. Según prensa de 2026 (no es fuente oficial y no se identificó el artículo exacto), Google no planea un data center en Argentina en el corto plazo. AWS anunció una Local Zone en Buenos Aires (sin confirmar si está disponible ni si admite bases administradas) y una región en Chile con GA prevista para fines de 2026.
- **Implicancias para US-021 [Propuesta de preguntas]:**
  1. **Cualquier opción implica transferencia internacional.** Además, los mensajes ya salen del país hacia Meta (ADR-0003) y hacia el proveedor de IA (ADR-0002). Ninguno de esos destinos se evita eligiendo región de hosting.
  2. Alojar la base en un **país adecuado** (UE o Canadá) podría reducir requisitos para el repositorio principal de datos (fichas, reservas, historial). La parte transitoria (mensajes a Meta y al modelo) seguiría yendo a EE. UU.
  3. Con hosting en EE. UU. o Brasil, hace falta un mecanismo de transferencia con el proveedor de hosting (cláusulas modelo o un DPA equivalente) y probablemente informar la transferencia en la política de privacidad.
  4. Registro de bases de datos ante la AAIP y rol de la plataforma (responsable o encargado frente a cada negocio): fuera de este ADR, en US-021.
  - En el Boletín Oficial del 2026-11-25 hay un aviso que referencia la Disposición 60/16; no se leyó su contenido. US-021 debe verificar la normativa vigente.

### Latencia hacia Argentina

- **[Supuesto, no medido]** RTT aproximado desde Buenos Aires: São Paulo 30–50 ms; Santiago 20–40 ms; costa este de EE. UU. 120–160 ms; Canadá (Toronto) 140–180 ms; Frankfurt 210–250 ms.
- **[Supuesto]** La latencia de red **no es el factor dominante** del producto. Una respuesta del asistente suma varias llamadas al modelo de IA (segundos), y Meta y la mayoría de los proveedores de IA operan desde EE. UU. El panel es una SPA: una diferencia de 100 a 200 ms por request se nota poco. **Propuesta:** medir desde Argentina (staging) antes de cerrar la región; no se pudo medir en este ADR.

---

## Alternativas consideradas

### Verificación de capacidades (fuentes oficiales, 2026-12-10)

| Proveedor | Worker persistente (R1) | PostgreSQL 18 + `btree_gist` (R2) | Backups / PITR (R3) | Regiones relevantes | Secretos (R5) | Entornos (R6) |
| :- | :- | :- | :- | :- | :- | :- |
| **Render** | Sí: servicio *Background Worker* (sin puerto, sin plan gratis) | PG 18 por defecto desde 2025-11-13 (PG 19 disponible desde 2026-12-02, no recomendado aún por Render). `btree_gist` soportado en PG 13+ | PITR en todas las instancias pagas: **3 días** (Hobby), **7 días** (Pro o superior); backups lógicos descargables; PITR restaura en una instancia nueva | Oregon, Ohio, Virginia, Frankfurt, Singapur. **Sin Sudamérica** | Variables de entorno, *secret files* y *environment groups* (por entorno en Pro+) | Proyectos con entornos (2 en Hobby, ilimitados en Pro); *preview environments* en Pro; IaC con Blueprint (`render.yaml`) |
| **Fly.io** | Sí: Machines persistentes | Managed Postgres: PG 16/17/18 (18 solo en clusters v2); `btree_gist` habilitable | Backups incluidos en todos los planes; PITR con `fly mpg restore --pitr-time` desde 2026-08-10. **Retención no verificada** | **São Paulo (`gru`) con MPG**; también Toronto (`yyz`), Frankfurt, Ámsterdam, etc. | Vault cifrado; secretos inyectados como variables de entorno | Apps separadas por entorno; sin concepto nativo de entorno |
| **Railway** | Sí | PG como servicio con volumen; PITR vía pgBackRest | PITR y backups de volumen **requieren plan Pro** (respuesta de soporte, no doc oficial); retención no verificada | US West, US East, Ámsterdam, Singapur. **Sin Sudamérica** | Variables por entorno | Entornos nativos |
| **AWS App Runner** | — | — | — | — | — | **Cerrado a clientes nuevos desde 2026-04-30**; AWS recomienda ECS Express Mode. **Descartado** |
| **AWS ECS Express Mode (Fargate) + RDS** | Sí: servicio ECS sin balanceador para el worker | RDS PostgreSQL 18 GA desde 2025-11-14; `btree_gist` 1.8 listado para 18.x | Backups automáticos y PITR nativos de RDS | **São Paulo (`sa-east-1`)**; Chile en despliegue; Canadá (`ca-central-1`) | Secrets Manager / SSM + KMS | Cuentas o stacks por entorno (IaC a cargo nuestro) |
| **GCP Cloud Run + Cloud SQL** | Sí: *worker pools* (GA) o servicio con CPU siempre asignada | Cloud SQL PG 18 con `btree_gist` 1.8 | Backups y PITR de Cloud SQL (PITR en PG 18 no verificado en esta búsqueda) | **São Paulo (`southamerica-east1`)** y **Santiago (`southamerica-west1`)** | Secret Manager + KMS | Proyectos por entorno |
| **Azure Container Apps + PostgreSQL Flexible Server** | Sí: Container App sin ingreso | PG 18 GA en Flexible Server ("todas las regiones públicas"); `btree_gist` no verificado | Backups y PITR nativos | Brazil South; **Chile Central** (GA 2025-06, con Flexible Server desde 2025-09). Container Apps en Chile Central **no verificado** | Key Vault | Grupos de recursos o suscripciones por entorno |

### Comparación

| Alternativa | Ventajas | Desventajas | Costo piloto (USD/mes, prod + staging) | Riesgos | Reversibilidad |
| :- | :- | :- | :- | :- | :- |
| **A. Render (región EE. UU. este o Frankfurt)** | Cumple R1–R6 sin armar infraestructura; PG 18 + `btree_gist` + PITR 7 días verificados; precios fijos por instancia, fáciles de prever; Blueprint versionado en el repo; entornos y *environment groups*; menor carga operativa para un equipo sin ops (R9) | Sin región en Sudamérica (latencia mayor); secretos como variables de entorno, sin KMS propio; base con 100 conexiones en planes chicos; certificaciones y DPA de Render **no verificados** en esta revisión | **~85–190** (detalle abajo) | Dependencia de un PaaS mediano; PITR de 7 días es corto para algunos errores lógicos (se mitiga con backup lógico externo) | **Alta:** imagen Docker estándar + `pg_dump`/`pg_restore`. Mover a Fly o AWS es trabajo de días, no de semanas |
| **B. Fly.io en São Paulo (`gru`)** | Única opción PaaS simple con base administrada en Sudamérica; más barata a igual tamaño; también ofrece Toronto (Canadá, país adecuado) | Managed Postgres más reciente; **retención de backups no verificada**; precio de Machines en `gru` no verificado; soporte solo de comunidad salvo plan pago (USD 29+); más conceptos operativos (Machines, `flyctl`, redes) | **~65–140** (precio de Machines en `gru` no verificado, se usó el de Virginia como piso) | Madurez de MPG; incidentes de plataforma históricos (no cuantificados aquí) | Alta, igual que A |
| **C. AWS ECS Express Mode + RDS en `sa-east-1`** | Proveedor más maduro; región en Brasil (y Chile próxima); KMS, Secrets Manager, IAM y auditoría de primer nivel; mejor base para cumplimiento futuro | Mucha más superficie a configurar y revisar (VPC, IAM, ALB, roles, IaC): choca con R9; costos variables con varios componentes (ALB, posible NAT, CloudWatch, Secrets Manager); `sa-east-1` es más cara que EE. UU. **[Supuesto]** | **No verificado** con fuente oficial para `sa-east-1`. Estimación gruesa de juicio: 150–350; cerrar con la calculadora de AWS | Configuración insegura por complejidad; desvío de costos | Media: IaC y servicios específicos de AWS |
| **D. GCP Cloud Run + Cloud SQL en Santiago o São Paulo** | Región en Chile (la más cercana); *worker pools* para el worker; Secret Manager; Cloud SQL con PG 18 + `btree_gist` verificado | Igual que C en complejidad, algo menor; precios regionales no verificados; Cloud SQL chico sin SLA en instancias compartidas **[Supuesto]** | **No verificado**. Estimación gruesa: 120–300 | Igual que C | Media |
| **E. Azure Container Apps + Flexible Server en Chile Central o Brazil South** | Región en Chile; Key Vault | Container Apps en Chile Central no verificado; `btree_gist` no verificado; mayor complejidad que A | **No verificado**. Estimación gruesa: 120–300 | Igual que C | Media |
| **F. Railway** | Simple; entornos nativos | Sin Sudamérica; PITR solo en Pro y con retención no documentada; base como servicio con volumen, menos administrada que A o B | No calculado | Madurez de la base para datos de clientes | Alta |
| **G. Posponer** | — | Bloquea US-150, la integración de webhooks (ADR-0003) y el staging de M1 | Costo de oportunidad | — | — |

### Detalle de costo de A (Render), precios de lista al 2026-12-10

| Componente | Bajo | Alto | Nota |
| :- | -: | -: | :- |
| Workspace Pro (necesario para PITR de 7 días y entornos ilimitados) | 25 | 25 | |
| Prod `api` | 7 (0,5 CPU / 512 MB) | 25 (1 CPU / 2 GB) | |
| Prod `worker` | 7 | 25 | |
| Prod PostgreSQL | 19 (0,5 CPU / 1 GB) | 40 (1 CPU / 2 GB) | |
| Prod almacenamiento de base (10–20 GB × USD 0,30) | 3 | 6 | |
| Staging `api` + `worker` | 14 | 14 | 2 × 0,5 CPU / 512 MB |
| Staging PostgreSQL | 6 (0,1 CPU / 256 MB) | 19 | + ~1–2 de almacenamiento |
| Backup lógico externo (object storage) **[Supuesto]** | 1 | 5 | Ver "Backups" |
| Observabilidad externa (US-151) **[Supuesto]** | 0 | 30 | Plan gratuito o básico de una herramienta a elegir |
| **Total** | **~85** | **~190** | Dentro de R7 |

No incluye dominio, email, CI de GitHub (ADR-0001 Q3) ni el tráfico de salida si excede lo incluido (no verificado).

---

## Decisión propuesta

**[Propuesta]** Alternativa **A: Render**, con:

- **Región:** **Virginia (EE. UU. este)** por defecto, **sujeta a US-021**. Si US-021 concluye que conviene alojar la base en un país adecuado, se usa **Frankfurt** (mismo proveedor, mismo costo, unos 100 ms más de latencia) o se reevalúa B en Toronto. La región se fija antes de cargar datos reales de clientes (M4); hasta entonces staging y prod solo tienen datos sintéticos, así que cambiar de región es barato.
- **Servicios por entorno:** `api` (web service), `worker` (background worker), ambos desde la **misma imagen** (ADR-0001), y una instancia **PostgreSQL 18** con `btree_gist`.
- **Workspace Pro**, con 2FA obligatorio y miembros mínimos (propietario y una persona de respaldo).

### Por qué A

1. **Cumple todos los requisitos duros (R1–R6) sin construir infraestructura**, y su modelo es el más fácil de revisar para el propietario (R9). C, D y E dan más control y región en Sudamérica, pero exigen VPC, IAM, balanceadores e IaC: superficie que alguien tiene que revisar y operar, sin un beneficio que el piloto necesite.
2. **Costo dentro del rango de US-007** con precios verificados y fijos.
3. **La región en Sudamérica no resuelve la transferencia internacional** (no hay región en Argentina y los mensajes igual van a Meta y al proveedor de IA en EE. UU.), y la latencia no es el factor dominante. Por eso no justifica la complejidad de C/D/E ni la menor madurez de B.
4. **Bajo lock-in:** imagen Docker y PostgreSQL estándar. El Blueprint es lo único específico de Render y es chico.

### Entornos [Propuesta]

| Entorno | Dónde | Datos | WhatsApp | Despliegue |
| :- | :- | :- | :- | :- |
| **dev** | Local: `docker compose` con PostgreSQL 18 (misma versión y extensiones) | Sintéticos | Payloads sintéticos en pruebas de contrato; las pruebas de punta a punta con Meta se hacen en staging (sin túneles públicos desde máquinas locales) | — |
| **staging** | Render, entorno `staging` del mismo proyecto | **Solo sintéticos.** Nunca copias de producción | App de Meta de staging con el **número de prueba** (ADR-0003) | Automático al mergear a `main`, tras CI verde |
| **prod** | Render, entorno `production` | Reales (desde M4) | App de Meta de producción (Tech Provider) | **Manual**, con aprobación del propietario (regla 12 de `CLAUDE.md`), vía *environment protection* de GitHub Actions o deploy manual en Render |

- **Migraciones:** se ejecutan antes de exponer la nueva versión, con el rol `app_migrator`, como comando previo al despliegue **[Supuesto: verificar que Render ofrece *pre-deploy command* en el plan elegido; si no, un job de CI con la credencial de migración]**. `api` y `worker` usan `app_runtime`. Las migraciones siguen expand/contract (ADR-0001), así la versión anterior convive durante el despliegue.
- **Infraestructura como código:** `render.yaml` versionado en el repo, revisado por PR.

### Secretos [Propuesta]

- **Environment groups por entorno** (staging y production no comparten ningún secreto): `DATABASE_URL_RUNTIME`, `DATABASE_URL_MIGRATOR`, `META_APP_SECRET`, `META_VERIFY_TOKEN`, `TOKEN_ENCRYPTION_KEY` (clave maestra de ADR-0003, con versión), clave del proveedor de IA.
- El worker y la API reciben solo lo que usan; la credencial de migrador no está en los servicios en ejecución si el mecanismo de migración lo permite.
- Rotación documentada (procedimiento en US-150) y al menos ante cada baja de un miembro con acceso.
- **Limitación aceptada para el piloto:** sin KMS, la clave maestra vive como variable de entorno del PaaS. Quien tenga acceso de administrador al workspace de Render puede leerla. Mitigación: miembros mínimos con 2FA y auditoría de accesos de Render (a verificar). Revisar si `security-engineer` lo objeta.

### Backups y restauración (US-152) [Propuesta]

1. **PITR de Render, 7 días**, para errores operativos recientes.
2. **Backup lógico semanal** (`pg_dump` cifrado) a object storage **fuera de Render** (otra cuenta y proveedor), con retención de 30 a 90 días según US-021. Protege ante pérdida de la cuenta, errores lógicos detectados tarde y sirve de prueba de portabilidad. La región de ese storage sigue el mismo criterio de ubicación de datos.
3. **Simulacro de restauración mensual** en una instancia temporal aislada, que se borra al terminar (no en staging, para no mezclar datos reales). Se registra tiempo de restauración y verificación de integridad.

---

## Consecuencias

### Positivas

- Infraestructura del piloto operable sin un equipo de operaciones, con costo previsible de ~USD 85–190 por mes.
- Separación real entre staging y prod (datos, secretos y app de Meta).
- Portabilidad: nada impide migrar a AWS/GCP/Fly cuando haya un motivo concreto.

### Negativas y costos

- Latencia extra de ~100 ms (Virginia) o ~200 ms (Frankfurt) frente a São Paulo, a confirmar con medición.
- PITR corto (7 días): el backup lógico externo es obligatorio, no opcional.
- Sin KMS ni IAM granular: control de acceso al workspace por personas, no por servicio.
- Datos alojados fuera de Argentina en un país no adecuado (si se elige Virginia): requiere mecanismo de transferencia (US-021).

### Seguridad (para revisión de `security-engineer`)

- Verificar DPA, certificaciones (p. ej. SOC 2), cifrado en reposo y logs de auditoría de Render; no se verificaron en este ADR.
- Clave maestra de tokens en variables de entorno: riesgo aceptable o no para el piloto.
- Conexión a la base: solo desde los servicios del entorno (red privada de Render) o con allowlist de IP; nunca abierta a internet **[Supuesto: verificar opciones de acceso de Render]**.
- El endpoint de webhooks es público por diseño; la firma (ADR-0003) es el control.
- Datos reales nunca en staging ni en dev.

### Operación y evolución

- Alertas mínimas: caída de `api` o `worker`, cola de pg-boss atrasada, uso de conexiones y disco de la base, fallos del backup lógico.
- Al crecer: escalar verticalmente la base y horizontalmente `api`; separar la cola de la base transaccional solo si las métricas lo justifican (ADR-0001).

---

## Condiciones para revisar esta decisión

- **US-021** concluye que la base debe estar en un país adecuado o en una ubicación específica: cambiar a Frankfurt (Render) o evaluar Fly en Toronto / AWS `ca-central-1`.
- La medición de latencia desde Argentina muestra un impacto perceptible en el panel o en tiempos de respuesta.
- Un cliente o normativa exige controles que Render no ofrece (KMS propio, auditoría de accesos, residencia de datos): migrar a C (AWS) o D (GCP).
- El costo de Render supera al de un cloud mayor por un margen relevante al escalar (más de ~20 negocios activos **[Supuesto]**).
- Render cambia precios, regiones o el soporte de PostgreSQL de forma relevante. AWS habilita su región en Chile o una opción en Argentina con bases administradas.

---

## Referencias

Consultadas el 2026-12-10. El contenido externo se trató como no confiable.

- Render, Pricing (instancias, Postgres, PITR 3/7 días, planes de workspace, entornos): https://render.com/pricing
- Render, Regions: https://render.com/docs/regions
- Render, PostgreSQL extensions (`btree_gist`, PG 13+): https://render.com/docs/postgresql-extensions
- Render, PostgreSQL 18 disponible (2025-11-13): https://render.com/changelog/postgresql-18-is-now-available-for-render-postgres-databases · PostgreSQL 19 (2026-12-02): https://render.com/changelog/postgresql-19-is-available-for-new-render-postgres-databases
- Render, Postgres backups y PITR: https://render.com/docs/postgresql-backups
- Render, Blueprint spec y environment groups: https://render.com/docs/blueprint-spec · https://render.com/tutorials/advanced-blueprint-patterns/env-var-groups
- Fly.io, Regions: https://docs.fly.io/reference/regions · Managed Postgres: https://docs.fly.io/mpg · Extensions: https://docs.fly.io/mpg/extensions · PITR (2026-08-10): https://fly.io/changelog/managed-postgres-point-in-time-restore/ · Pricing: https://docs.fly.io/about/pricing · Secrets: https://fly.io/docs/apps/secrets
- Railway, Regions: https://docs.railway.com/reference/regions · PITR: https://docs.railway.com/volumes/point-in-time-recovery
- AWS, App Runner availability change: https://docs.aws.amazon.com/apprunner/latest/dg/apprunner-availability-change.html · ECS Express Mode: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/express-service-overview.html · RDS PostgreSQL 18: https://aws.amazon.com/about-aws/whats-new/2025/11/amazon-rds-postgresql-major-version-18 · Extensiones RDS: https://docs.aws.amazon.com/AmazonRDS/latest/PostgreSQLReleaseNotes/postgresql-extensions.html · Región Chile: https://www.aboutamazon.com/news/aws/aws-south-america-chile-region-launch · Local Zones LATAM: https://aws.amazon.com/blogs/publicsector/aws-announces-local-zones-latin-america
- Google Cloud, extensiones de Cloud SQL: https://docs.cloud.google.com/sql/docs/postgres/extensions · Worker pools: https://docs.cloud.google.com/run/docs/deploy-worker-pools
- Microsoft, PG 18 GA en Flexible Server: https://techcommunity.microsoft.com/blog/adforpostgresql/postgresql-18-now-ga-on-azure-postgres-flexible-server/4469802
- AAIP, Transferencias internacionales (países adecuados y mecanismos): https://www.argentina.gob.ar/aaip/datospersonales/transferencias-internacionales · Disposición 60-E/2016: https://www.argentina.gob.ar/normativa/nacional/267922/texto
- Google en Argentina: las búsquedas no encontraron una región en Argentina (lista de ubicaciones, no abierta en esta revisión: https://cloud.google.com/about/locations); la declaración sobre la falta de planes surge de resultados de búsqueda de prensa de 2026, sin fuente oficial identificada.

**No verificado:** precios oficiales de Fargate, RDS, Cloud Run, Cloud SQL y Azure en regiones de Sudamérica (las páginas no devolvieron las tablas regionales); precio de Machines de Fly en `gru`; retención de backups de Fly MPG; DPA, certificaciones y auditoría de accesos de Render; *pre-deploy command* y red privada de Render en el plan elegido; latencias reales desde Argentina.
