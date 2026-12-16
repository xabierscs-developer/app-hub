# Matriz requisito → implementación → evidencia

La especificación completa es implementation.md. Esta matriz diferencia base
implementada de funcionalidad futura: **el producto completo no está terminado**.

| Fase / requisito | Implementación | Verificación |
|---|---|---|
| 1: separación de proyectos | mic-gymtrackingai, spa-gymtrackingai, app-hub/apps/gymtrackingai | builds autocontenidos y contrato idéntico |
| 1: versiones reproducibles | POM, Maven Wrapper/checksum, package-lock, Dockerfiles/digests | verify backend, npm ci/check, construcción de imágenes |
| 1: esquema inicial en PostgreSQL | Flyway V1–V7 | FoundationTest, PostgreSQL real con Testcontainers |
| 1: constraints privadas anidadas | FK (id,user_id) en sesiones/items/series y planificación | FoundationTest.privateNestedRowsCannotReferenceAnotherOwner |
| 1: catálogo global sin datos demo | V4, IA/registro false | FoundationTest.migrationsRunOnEmptyPostgresAndSeedOnlyGlobalCatalog |
| 1: contrato inicial exacto | OpenAPI canónico, copias, TS generado | prueba de mapeos Spring, api:check, verify-contracts.py |
| 1: API cerrada, CSRF, no-store | SecurityConfiguration, RequestIdFilter | FoundationTest.apiIsClosedAndCsrfRemainsEnabled, publicInfoContainsNoCredentialsOrPrivateData y realHttpPreservesCsrfStatusThroughErrorDispatch |
| 1: desarrollo mismo origen | compose.dev.yaml, nginx /api, Vite proxy | arranque conjunto y smoke HTTP final correctos; Playwright de estado y accesibilidad en escritorio y móvil |
| 1: calidad y CI | workflows de verificación, Spotless, ESLint, TypeScript, Vitest | comandos y resultados en verification.md |
| 1: salud | Actuator readiness/liveness privado, healthz nginx | healthchecks Compose y lectura HTTP |
| 2: identidad y ADMIN | Argon2id, tokens hash de un uso, outbox cifrada SMTP, bootstrap/recuperación no web, sesiones revocables, límites persistentes, reauth y bloqueo último ADMIN; SPA conectada | IdentityTest (14), IdentitySettingsTest (2), BootstrapCliIT; frontend AuthPage (4). Recorrido E2E con Mailpit correcto en escritorio y móvil; ver verification.md |
| 3: perfil y catálogo | Objetivos, preferencias, catálogo privado/global, edición y archivo | IdentityTest, Catalog.test.tsx y training.spec.ts |
| 3: planificación | Rutinas ordenadas, objetivos, duplicación, archivo, calendario semanal, descansos y reprogramación | Training.test.ts, IdentityTest.privateTrainingSnapshotsSurviveRetriesAndTemplateChanges y Playwright |
| 3: registro | /entrenar, series, sesiones mixtas, temporizador, instantáneas y marcas por ejercicio | Playwright crea, edita, completa y duplica fuerza con spinning y actividad personalizada. Modificar la plantilla conserva el histórico |
| 4: sincronización parcial | IndexedDB por cuenta, debounce, guardado manual, If-Match, ETag, idempotencia, conflicto con copia, aviso y limpieza al salir | Playwright recupera tras cerrar pestaña y reconectar, compara dos pestañas. Pendientes en [guía de entrenamiento](training.md) |
| 5: métricas y perfil físico | Solo almacenamiento inicial de medidas | PENDIENTE: fórmulas/versiones, fuerza relativa histórica, conversiones, no futura, puntuación independiente de físicos, estados NO_DATA/descanso |
| 6: IA global | Solo configuración cerrada en DB | PENDIENTE: adaptadores reales, tarifas, ledger/reservas concurrentes, privacidad de contexto y chat/informes |
| 7: jobs/cierre/outbox | Outbox de identidad con lease, recuperación y SMTP/reintentos limitados | SMTP Mailpit probado en identidad. PENDIENTE: workers de jobs, heartbeat, DST, cierre/reconciliación y SMTP del propietario |
| 8: privacidad/experiencia | Estado real de instalación responsive; temas; sin datos fitness | PENDIENTE: exportación/CSV, purga, consentimientos y pantallas privadas completas |
| 9: operación final | Compose por digest, plantillas edge y guías de preparación | PENDIENTE: release PRE/PRO real, backup cifrado externo y restore con supresiones, guías finales y E2E completo de 12 pasos |

Una FK de propietario no demuestra aislamiento HTTP de recursos fitness: ese
criterio exige pruebas negativas de API cuando existan los endpoints. Las pruebas de identidad actuales tampoco demuestran autorización de recursos
fitness todavía inexistentes.
