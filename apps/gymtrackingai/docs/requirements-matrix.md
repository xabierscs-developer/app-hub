# Matriz requisito → implementación → evidencia

La especificación completa es el [plan de implementación](../implementation.md). Esta matriz diferencia base
implementada de funcionalidad futura: **el producto completo no está terminado**.

| Fase / requisito | Implementación | Verificación |
|---|---|---|
| 1: separación de proyectos | mic-gymtrackingai, spa-gymtrackingai, app-hub/apps/gymtrackingai | builds autocontenidos y contrato idéntico |
| 1: versiones reproducibles | POM, Maven Wrapper/checksum, package-lock, Dockerfiles/digests | verify backend, npm ci/check, construcción de imágenes |
| 1: esquema inicial en PostgreSQL | Flyway V1–V11 | FoundationTest, PostgreSQL real con Testcontainers |
| 1: constraints privadas anidadas | FK (id,user_id) en sesiones/items/series y planificación | FoundationTest.privateNestedRowsCannotReferenceAnotherOwner |
| 1: catálogo global sin datos demo | V4, IA/registro false | FoundationTest.migrationsRunOnEmptyPostgresAndSeedOnlyGlobalCatalog |
| 1: contrato inicial exacto | OpenAPI canónico, copias, TS generado | prueba de mapeos Spring, api:check, verify-contracts.py |
| 1: API cerrada, CSRF, no-store | SecurityConfiguration, RequestIdFilter | FoundationTest.apiIsClosedAndCsrfRemainsEnabled, publicInfoContainsNoCredentialsOrPrivateData y realHttpPreservesCsrfStatusThroughErrorDispatch |
| 1: desarrollo mismo origen | compose.dev.yaml, nginx /api, Vite proxy | arranque conjunto y smoke HTTP final correctos; Playwright de estado y accesibilidad en escritorio y móvil |
| 1: calidad y CI | workflows de verificación, Spotless, ESLint, TypeScript, Vitest | comandos y resultados en verification.md |
| 1: salud | Actuator readiness/liveness privado, healthz nginx | healthchecks Compose y lectura HTTP |
| 2: identidad y ADMIN | Argon2id, tokens hash de un uso, outbox cifrada SMTP, bootstrap/recuperación no web, sesiones revocables, límites persistentes, reauth y bloqueo último ADMIN; SPA conectada | IdentityTest (15), IdentitySettingsTest (2), BootstrapCliIT; frontend AuthPage (4). Recorrido E2E con Mailpit correcto en escritorio y móvil; ver verification.md |
| 3: perfil y catálogo | Objetivos, preferencias, catálogo privado/global, edición y archivo | IdentityTest, Catalog.test.tsx y training.spec.ts |
| 3: planificación | Rutinas ordenadas, objetivos, duplicación, archivo, calendario semanal, descansos y reprogramación | Training.test.ts, IdentityTest.privateTrainingSnapshotsSurviveRetriesAndTemplateChanges y Playwright |
| 3: registro | /entrenar, series, sesiones mixtas, temporizador, instantáneas y marcas por ejercicio | Playwright crea, edita, completa y duplica fuerza con spinning y actividad personalizada. Modificar la plantilla conserva el histórico |
| 4: sincronización y PWA | IndexedDB por cuenta, debounce, guardado manual, If-Match, ETag, idempotencia, conflicto con copia, aviso y limpieza al salir | Playwright valida arranque sin red, pérdida de respuesta, copia ante conflicto, expiración, exportación y aislamiento al cambiar de cuenta. Ver [guía](training.md) |
| 5: métricas y perfil físico | [Progreso](progress.md), medidas, recuperación, récords, seguimiento versionado y gráficas | ProgressTest, IdentityTest y progress.spec.ts verifican fórmulas, aislamiento, huecos, conversiones, correcciones y recálculo explícito |
| 6. Configuración y proveedores | [Guía de IA](ai.md), AiController, Providers, AiPage y contrato 0.9.0 | IdentityTest con Fixture local, denegación USER, credencial ausente, OpenAI y DeepSeek, 401, 429 y 503 |
| 6. Gasto | V9, tarifas inmutables por revisión, reserva y liquidación en usage_ledger | aiConcurrentReservations, aiRetriesAndUnknown y aiRetryKeepsOriginalAndRechecksConsent |
| 6. Contexto y aislamiento | AiContext, consentimiento por proveedor y frecuencia, JSON Schema, métricas del servidor, borrado del hilo | privateTrainingSnapshotsSurviveRetriesAndTemplateChanges, aiConsentAndPrivateChat y AiPage.test.tsx. Sin credenciales reales |
| 7. Calendario y cierres | [V10, cursores y cierres](jobs.md), Completion, cambios tardíos | jobsCalendarSurvivesDstRestartAndZoneChange y jobsAcrossMidnightAndLateSync. NO_DATA sin puntuación, cambio DST, zona, borradores y recálculo |
| 7. Trabajadores y gasto | FitnessJobs, lease, heartbeat, reservas y recuperación | jobsLeaseFencingAndRecovery, jobsRestartAfterReservationNeverResends y jobsAcrossMidnightAndLateSync con 503 y reintento |
| 7. Correo y operación | MailOutbox cifrada, JobsController y panel ADMIN | Mailpit, jobsRecheckConsentAndWeeklyMail, Jobs.test.tsx. SMTP del propietario pendiente de puesta en servicio |
| 8. Exportación | [Privacidad](privacy.md), PrivacyController, PrivacyWorker, PersonalData, JSON y CSV, 24 horas | privacyDownloadsArePrivateSafeAndTemporary incluye otra cuenta, ADMIN, caducidad y fórmulas. privateTrainingSnapshotsSurviveRetriesAndTemplateChanges cubre métricas e informes |
| 8. Borrado | V11, cancelación, purga, registro de bajas y scripts/suppressions.sh | privacyPurgeRetainsUncertainSpendAndReplaysSuppression fuerza fallo y reintento con gasto incierto. Borrado por ADMIN en la prueba de entrenamiento |
| 8. Experiencia | Privacidad y avisos, estados de espera y error, temas Awesomic, avisos privados y correo de seguridad | privacy.spec.ts con cuenta desechable, Chromium, teclado y axe. Ver alcance en [verificación](verification.md) |
| 9. Preparación y seguridad | [Operación](operations.md), update.py, Compose, secretos configtree, Caddy, smoke.py | check-release.py acepta PRE/PRO sintéticos y rechaza cuatro configuraciones inseguras por entorno. Pendientes HTTPS, SMTP, logs, imágenes de release y despliegue en destino |
| 9. Continuidad | recovery.sh, suppressions.sh y acceptance.sh | Reinicio del MIC y recuperación GPG en otra base sin red. Timers dedicados preparados. Pendientes destinos externos, réplica por evento y RPO/RTO en destino |
| 9. Demostración | DeliveryFixture, delivery.spec.ts, acceptance.sh y guías de [usuario](user-guide.md) y [ADMIN](admin-guide.md) | 12 pasos en laboratorio. Los servicios externos se simulan. Workflow transversal preparado en app-hub; consultar el resultado de cada ejecución |
| 10. Diseño y experiencia | Planificada en la sección 10.1–10.3 de la fase 10. Inter, tokens, componentes, Inicio y navegación móvil | Pendientes capturas antes y después, accesibilidad y regresiones en móvil y escritorio con ambos temas |

Las pruebas HTTP de catálogo, perfil y entrenamiento incluyen un propietario,
otra cuenta y ADMIN. Cada recurso nuevo debe ampliar esta cobertura.
