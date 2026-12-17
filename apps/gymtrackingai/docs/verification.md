# Verificación

## Fase 9 · Ensayo local y preparación de operación

Se partió de MIC 7c759dd, SPA d09a414 y app-hub a21d201 con las ocho
comprobaciones de CI correctas. Revisiones ensayadas MIC f904906,
SPA 768fbb2 y app-hub fc07ece. Las PR siguen abiertas hacia develop.
Pasaron las ocho comprobaciones remotas de estas revisiones.

### Compilación y controles

- Maven Wrapper offline con Java 21, spotless:apply verify. Pasaron 40
  pruebas de Surefire y BootstrapCliIT. Se comprobó que el JAR contiene
  Providers y excluye DeliveryFixture. Incluye los dos proveedores HTTP
  simulados y límites de reserva concurrentes.
- npm run check pasó contrato, lint, tipos, 15 pruebas y build. El contrato
  0.9.0 sigue coincidiendo en las tres copias según verify-contracts.py.
- validate-catalog.py, validate-compose.py y ShellCheck sobre acceptance.sh,
  recovery.sh y suppressions.sh. check-release.py validó PRE y PRO con
  secretos temporales y rechazó HTTP, SMTP sin autenticación, etiqueta sin
  digest y grupo incorrecto en cada entorno. No se ejecutó update.py --apply.

### Regresión de entrenamiento

El recorrido reveló una carrera al recuperar un borrador entre la lectura del
calendario y la confirmación de una revisión. Se espera la sincronización que
ya esté en curso y solo se adopta una revisión en caché si corresponde al
comando previo exacto. Se evita además que el inicio de sesión recargue su
propia pestaña. Tras corregir también un reintento prematuro, pasaron los
cuatro casos de escritorio de offline.spec.ts y training.spec.ts contra la
SPA compilada y el MIC local. Cubren reapertura sin red, pérdida de respuesta
tras commit, registro mixto y conflicto real entre dos pestañas.

### Demostración de la sección 15

Se ejecutó scripts/acceptance.sh siguiendo [operación](operations.md). Se
usaron datos sintéticos, PostgreSQL 17.7, Mailpit y Chromium de escritorio,
con la SPA compilada en Vite preview. El MIC local usa el classpath de
pruebas y el servidor HTTP de Fixture. Sin credenciales de IA reales.

| Pasos | Evidencia |
| --- | --- |
| 1–3 | CLI del JAR sobre base vacía, ADMIN configuró proveedor, tarifa, presupuesto y registro. Alta y verificación mediante enlace recibido en Mailpit |
| 4–6 | Rutina de fuerza de ocho repeticiones, autoguardado, nota sin conexión, cierre y recuperación, spinning de 1200 s y 175 W, sesión completada |
| 7–8 | Consentimiento y generación manual de informe de sesión desde navegador. Se comprobó el resumen y la barra de repeticiones con su valor tabular de ocho |
| 9 | Se registró descanso por API con CSRF. Se adelantó el vencimiento del cursor de cierre en la base de prueba y se reinició el MIC sobre los mismos datos. Se verificaron UNPLANNED_REST y NO_DATA sin puntuación y la persistencia de la sesión |
| 10–11 | ADMIN suspendió y reactivó al usuario y envió el enlace de recuperación a Mailpit. Sesión del usuario revocada, lista de entrenamientos de ADMIN vacía e informe del usuario ausente de su consulta de IA |
| 12 | pg_dump comprimido y cifrado GPG, registro de una baja simulada posterior a la copia, nueva exportación cifrada de bajas y pg_restore en otro PostgreSQL sin red. Once migraciones, entrenamiento e informe vinculados, sin sesiones ni cuenta suprimida |

El cierre se comprobó tras las acciones ADMIN para aprovechar el reinicio.
La copia y recuperación de esta muestra tardaron 11 segundos desde el inicio
de pg_dump hasta las comprobaciones SQL. En un ensayo aparte se rechazaron
una copia truncada y un segundo restore sobre destino ocupado. El laboratorio
no abrió tráfico sobre la restauración ni midió un RTO de servicio completo.

### Pendiente de validación en destino

Publicación de imágenes de release por digest, instalación limpia PRE/PRO,
TLS y ACL reales, SMTP del propietario, rotación y alertas de logs,
almacenamiento externo cifrado con retención y réplica independiente de bajas.
Falta comprobar RPO de 24 h y RTO de 4 h con datos representativos, realizar
el smoke de servicio y automatizar la aceptación entre repositorios, revisión
de dependencias y detección de secretos en CI en la revisión de ese ensayo.

## Fase 8 · Privacidad y experiencia

Partida con las tres PR abiertas hacia develop, con ocho comprobaciones
correctas en MIC ef11c68, SPA 5e7fa46 y app-hub 85467bf. Revisiones de
implementación MIC 7c759dd, SPA d09a414 y app-hub 03b4b6a. Las ocho
comprobaciones de CI pasaron también en estas revisiones.

- Java 21, Maven Wrapper y PostgreSQL 17.7 con Mailpit en Testcontainers.
  Spotless y verify, 40 pruebas Surefire y una BootstrapCliIT. Migración
  V11 desde base vacía. Se vuelven a ejecutar los fixtures HTTP de OpenAI
  y DeepSeek y aiConcurrentReservations sin claves reales.
- IdentityTest comprueba la copia con sesión, rutina, métricas e informe,
  avisos de informe correcto y fallido, lectura privada, CSV hostil, rechazo
  de otra cuenta y ADMIN, no-store, caducidad y limpieza. Incluye solicitud
  propia con contraseña y desde ADMIN, revocación y eliminación de historial.
  Una referencia externa de prueba interrumpe la purga. Al avanzar el reloj
  se reintenta, desaparece el contenido y se mantiene UNKNOWN con coste
  reservado sin el UUID original.
- OpenAPI 0.9.0 validado con openapi-spec-validator y verify-contracts.py.
  npm run check valida tipos regenerados, lint, TypeScript, 15 pruebas
  Vitest y build.
- Chromium y MIC local, sin claves, sobre base desechable con ADMIN de prueba.
  tests/e2e/privacy.spec.ts pasa en escritorio claro de 1366 px y móvil
  oscuro de 375 px. Tab y Enter para abrir privacidad, preparar y descargar
  JSON y CSV y leer un aviso. Axe en esa pantalla sin infracciones para
  wcag2a, wcag2aa y wcag21aa. Entrenar, progreso, IA, perfil, ejercicios,
  cuenta y administración muestran encabezado sin desbordamiento horizontal.
  Es una comprobación de navegación, no una certificación WCAG del producto.
  Para reproducir con la cuenta local fixture@test.invalid, iniciar el MIC y
  la SPA con proxy local, proporcionar el archivo efímero de contraseña en
  PRIVACY_FIXTURE_FILE y ejecutar con E2E_BASE_URL=http://127.0.0.1:5173
  npm run test:e2e -- privacy --workers=1. Se omite sin esa configuración.
- En PostgreSQL aislado se extrajo el registro con snapshot, se simuló su
  ausencia en una base con la cuenta activa y se ejecutó replay dos veces
  con el MIC detenido. Quedaron cero usuarios de prueba. Ver
  [procedimiento](privacy.md). Pendientes réplica independiente, retenciones
  de infraestructura, restauración completa y demostración de la fase 9.

## Fase 7 · Cierres, análisis y correo

Partida comprobada en GitHub con las tres PR abiertas hacia develop y CI
correcta en MIC 440ddcb, SPA 6a68342 y app-hub bdddba6. La aceptación de
fase 6 se mantiene con ambos proveedores simulados.

Revisiones MIC ef11c68, SPA 5e7fa46 y contrato 8eabca3.

- Java 21 y Maven Wrapper, spotless:apply verify con PostgreSQL 17.7 y
  Mailpit en Testcontainers. Pasaron 38 pruebas de Surefire y BootstrapCliIT, sin fallos ni omisiones. Migración V10 sobre base vacía y comprobación
  de rutas Spring frente al contrato.
- Con reloj controlado en Europe/Madrid se verificaron la espera hasta el
  minuto cinco, el día de 23 horas de marzo y el instante tras el cambio
  de octubre. Repetir el barrido y cambiar a America/New_York no duplicó
  fechas. El atraso de 25 días se recuperó en lotes. La semana sin actividad
  quedó omitida y los días NO_DATA mantuvieron puntuación nula sin usar IA.
- Una sesión iniciada el domingo a las 23:59 UTC seguía en curso a las 00:06.
  Al completarla conservó el domingo, el cierre dejó de ser provisional y
  se encolaron análisis de sesión, día y semana. Mailpit recibió un único
  aviso semanal. Un 503 del fixture se reprogramó y los tres análisis
  terminaron correctamente con cuatro peticiones. Otra edición invalidó
  los resultados anteriores.
- Dos reclamaciones concurrentes sobre la misma fila, renovación y
  recuperación con otro trabajador. Se rechazó el heartbeat del propietario
  anterior y se comprobó el reintento ADMIN tras tres intentos agotados.
  Una reserva en vuelo con lease vencido quedó UNKNOWN sin segundo envío.
  La retirada de preferencias bloqueó el análisis y canceló el correo.
- npm run check con Node 24, 15 pruebas Vitest, ESLint, TypeScript y PWA.
  El panel distingue FAILED de UNKNOWN y pide confirmación antes de repetir.
  OpenAPI 0.8.0 validado con openapi-spec-validator y verify-contracts.py.
  Las copias, SHA-256 y tipos generados coinciden.

### Reinicio y navegador con el MIC real

En una base efímera PostgreSQL 17.7 se creó un ADMIN de prueba por CLI y se
arrancó el JAR con los trabajos desactivados. Se insertaron un trabajo en
cola y otro con concesión vencida. Tras detener el proceso y arrancarlo de
nuevo con trabajos activos, se recuperaron ambos, con uno y dos intentos
respectivamente. Al estar la IA desactivada, ambos terminaron en SKIPPED
con motivo AI_OFF. El cierre guardó NO_DATA, puntuación nula y cero filas
de consumo.

Playwright con Chromium y Vite preview contra ese MIC a 375 y 1366 píxeles
comprobó el inicio de sesión, la tabla de trabajos, la ausencia de
desbordamiento horizontal en administración, el bloqueo de envío con IA
desactivada, la recarga de las preferencias sin consentimiento y la
apertura de Entrenamiento. El proceso de prueba y su base se retiraron.

Sin llamadas reales a IA, SMTP del propietario, fusión ni despliegue.
La [guía operativa](jobs.md) describe la política de recuperación y sus límites.


## Fase 6 · IA y control de gasto

Revisiones MIC 440ddcb, SPA 6a68342 y contrato ef379f4. Antes de empezar,
GitHub confirmó las tres PR abiertas desde feat/seguimiento-fitness hacia
develop, con verify en ambos consumidores y seis comprobaciones correctas en
app-hub. Las revisiones iniciales fueron f36be7d, 3751aac y 131f672.

- Java 21 y Maven Wrapper con spotless:apply verify. Pasaron 33 pruebas de Surefire y BootstrapCliIT, sin omisiones ni fallos. Testcontainers con
  PostgreSQL 17.7 y Mailpit. Flyway V1–V9 sobre base vacía, contrato exacto
  de Spring y registro de entrenamiento antes de habilitar IA.
- IdentityTest con servidor HTTP de bucle local para ambos adaptadores.
  El informe acepta una referencia de repeticiones real, rechaza otra
  inventada y rechaza JSON sin campos obligatorios. Una edición lo marca
  obsoleto. Se verifica el aislamiento de informes e hilos ante ADMIN,
  denegación de ajustes a USER, borrado del chat, consentimiento revocable,
  cambio de proveedor y selección de peso y limitaciones.
- Cuatro carreras de cuatro peticiones sincronizadas con una barrera.
  En cada carrera se aisló un límite diferente, cuota personal, presupuesto
  mensual, cuota diaria global o concurrencia. Cada grupo produjo una
  solicitud al fixture, una respuesta 200 con estado UNKNOWN y tres 429.
  El reloj avanzó 32 días entre grupos sin borrar la contabilidad.
- DeepSeek recibió 429, 503 y éxito, con tres reservas. El 401 no se
  reintentó. El timeout mantuvo el máximo. Se verificaron conciliación única
  y reintento ADMIN de chat con reserva independiente sin revelar contenido.
- Node 24, npm ci y npm run check. Contrato, ESLint, TypeScript, 14 casos
  Vitest y build PWA correctos. AiPage.test.tsx cubre la IA apagada,
  categorías opcionales sin seleccionar, texto escapado y elección de hilo.
  Con Vite preview y Playwright en Chromium a 375 y 1366 px, una comprobación
  adicional con API interceptada abrió el panel ADMIN y envió un mensaje en
  /ia. La anchura del documento coincidió con cada viewport. Esta prueba
  no acredita un recorrido integrado de navegador con el MIC.
- La API de los fixtures no devolvió la credencial simulada. Búsqueda sin
  coincidencias de la credencial de prueba, el marcador de razonamiento y
  los nombres de las dos variables de clave en dist y en la salida de Maven.
- openapi-spec-validator 0.7.2, scripts/verify-contracts.py, validate-catalog.py,
  validate-compose.py y docker compose -f compose.dev.yaml config -q correctos.

No se usaron claves reales ni se contactó a proveedores. Quedan la validación
opcional con autorización expresa, los trabajos persistentes de fase 7 y la
demostración integral. Consulta la [guía de IA](ai.md) antes de activar el servicio.

## Resumen hasta la fase 5

El [plan](../implementation.md) recoge el estado vigente. Las secciones siguientes documentan ejecuciones sucesivas. Los aplazamientos anteriores de Playwright se resolvieron en las verificaciones posteriores.

- MIC `f36be7d` — 29 pruebas de Surefire y una de Failsafe.
- SPA `3751aac` — 12 pruebas de Vitest y build PWA correcto.
- Playwright — 14 casos de estado, entrenamiento, progreso y uso sin conexión, más dos de identidad con Mailpit. El caso móvil de identidad alcanzó el límite de solicitudes en una ejecución compartida y pasó al repetirlo en una base aislada sin cambiar el límite.
- La revisión visual a 375 y 1366 píxeles cubrió cuenta, progreso, entrenamiento, perfil, ejercicios y administración. La tabla de usuarios conserva desplazamiento interno sin ensanchar la página.

Estas comprobaciones locales no acreditan un despliegue PRE/PRO ni la restauración de una copia.

## Identidad 0.2.0 (rama de trabajo)

Frontend: `npm run check` correcto, seis pruebas Vitest, tipos, lint, contrato y
build/PWA. Backend: `mvn -B ... spotless:apply verify` correcto: 21 pruebas unitarias/de
integración (8 de base, 11 de identidad y 2 de configuración) y una integración
Failsafe del JAR administrativo; 22 en total, cero fallos, errores u omitidas.
El CLI prueba bootstrap una sola vez, recuperación de ADMIN y revocación de
sesiones, y rechazo de promoción de USER. PostgreSQL y SMTP Mailpit reales en
contenedores efímeros. OpenAPI, copias/SHA, yamllint y `make validate-compose`
correctos, incluidos dev/PRE/PRO. No se han reconstruido ni arrancado las imágenes
0.2.0; la integración por nginx/Compose de identidad aún queda pendiente. No se ha ejecutado Playwright para 0.2.0.

Commits locales: mic `451d26b`; spa `7973e95`, ambos en
`feat/identity-administration`, descendientes de develop y del commit de base.

Los repos mic/spa ya existen y se han preparado main, develop y ramas de trabajo
locales. El push inicial a mic devolvió 403. Tras habilitar el propietario los repos,
GitHub confirmó permiso de escritura y el push funcionó. main y develop se
publican desde el mismo commit inicial; las ramas de trabajo descienden de develop.
app-hub tiene PR #6; sus cuatro checks de fase 1 pasaron antes de esta actualización.
No se han publicado imágenes ni desplegado en el servidor del propietario.

Los resultados siguientes pertenecen exclusivamente a **fase 1 / versión 0.1.0**.
Sus imágenes no incluyen identidad y no sirven para verificar 0.2.0.

# Registro histórico de fase 1

Entorno Cloud de trabajo, 2026-12-15. **No es un despliegue en el servidor del
propietario ni una aceptación del producto completo.**

## Comprobaciones ejecutadas

| Comando / comprobación | Resultado |
|---|---|
| Java 21 + Maven 3.9.11, POM Spring Boot 4.2.0 | Compilación correcta |
| Maven Wrapper bin 3.3.4 desde distribución nueva, con SHA-256 | Maven 3.9.11 confirmado; no requiere Maven preinstalado |
| `mvn -B ... spotless:apply verify` | 8 pruebas, 0 fallos, 0 errores, 0 omitidas. Formato y JAR correctos |
| PostgreSQL 17.7 real con Testcontainers | Flyway V1–V4 sobre DB vacía; catálogo global; referencias privadas anidadas; objetivo cero inválido; schema Spring Session |
| Pruebas HTTP MockMvc | GET info, no-store, requestId, ausencia de secretos; API privada cerrada; CSRF activo; contrato exacto |
| `npm run check` con Node 24.22.3 | Contrato y tipos, ESLint, TypeScript, 2 pruebas Vitest, build y service worker correctos |
| `verify-contracts.py` | Contrato canónico y ambas copias idénticos; SHA-256 correcto |
| `openapi_spec_validator .../openapi.yaml` | Válido |
| `validate-catalog.py` de app-hub | 4 apps, 0 errores |
| `make validate-compose` | Todas las apps existentes y GymTrackingAI PRE/PRO/dev válidas |
| yamllint en nuevos Compose, OpenAPI y workflows | Correcto |
| actionlint por stdin, 3 workflows nuevos | Correcto |
| shellcheck del script portable | Correcto |
| Construcción backend multietapa desde fuentes | Correcta; imagen local gymtrackingai-api:phase1 |
| Construcción frontend multietapa desde fuentes | Correcta; imagen local gymtrackingai-spa:phase1, usuario 101 |
| `nginx -t` con imagen final y FS de solo lectura + tmpfs | Correcto |
| `docker compose -f compose.dev.yaml up --no-build -d --wait` | PostgreSQL, backend, frontend y Mailpit saludables |
| `scripts/smoke.py` sobre http://127.0.0.1:13000 | Correcto: React, API real, no-store, 401 sin sesión, 403 sin CSRF, Actuator externo 404 y healthz 200 |
| Reinicio de PostgreSQL y backend | Se cambió temporalmente revision de installation_settings a 17; persistió al reiniciar. Se restauró a 0 y se repitió smoke, correcto |
| Estado DB tras reinicio | 0 usuarios, 8 ejercicios globales, 4 migraciones; sin datos fitness demo |
| Playwright | 4 pruebas anteriores en Cloud pasaron; repetición sobre imágenes finales aplazada por petición del propietario |

## Playwright: repetición aplazada por el propietario

En este entorno Cloud se ejecutaron 4 pruebas Playwright (escritorio y móvil,
con axe-core, teclado y tema oscuro) y pasaron. Después el propietario indicó que
no le funciona desde su ubicación actual y que pedirá repetirlas cuando esté en
otro sitio. **No repetir Playwright hasta esa nueva petición.** La ejecución Cloud
previa no verifica su dispositivo, navegador o conectividad actuales. Tampoco se
debe presentar como una repetición sobre cambios posteriores de las imágenes.

Las comprobaciones de backend y smoke HTTP pueden continuar. La repetición de
Playwright queda expresamente pendiente por esa indicación, no por una prueba
fallida en este entorno.

## Condiciones del entorno y correcciones

- Docker usa **VFS** en un disco de aproximadamente 8 GB. La primera construcción
  agotó disco por duplicación de capas. Los Dockerfiles usan mounts BuildKit y
  cachés para reducir capas con fuentes/dependencias. Se liberó caché de build
  no utilizada, sin borrar datos ni volúmenes existentes. Build y arranque se
  verifican por separado para no superar el límite.
- La red de builds no resolvía el proxy y las imágenes base no incluían su CA.
  Se usaron el proxy heredado, `--add-host` con la dirección observada, certificados
  de confianza montados como secretos BuildKit y settings Maven del entorno.
  **No se desactivó TLS ni se copiaron credenciales o CA de entorno al runtime.**
- El wrapper inicial solo script cambiaba ZIP a tar.gz si no había unzip, lo que
  no sirve con un checksum ZIP fijo. Se usa el wrapper oficial tipo bin, con JAR
  y checksum: descarga/extracción mediante Java, validado desde un cache nuevo.
- TypeScript se fijó a 5.9.3 por compatibilidad con typescript-eslint. Se usa
  ESLint 10. Los permisos de configuración nginx se fijan en COPY a 0644 para
  que UID 101 pueda leerla independientemente del umask de la máquina de origen;
  el directorio de plantillas se fija a 0755. El healthcheck usa `wget -Y off`
  exclusivamente contra loopback: BusyBox no respetaba NO_PROXY y el proxy del
  entorno devolvía 403 a la sonda local.
- El smoke real encontró una diferencia que MockMvc no mostraba: el dispatch
  ERROR convertía 403 CSRF en 401. Se permite solo el dispatcher interno ERROR,
  manteniendo `/error` directo protegido. El filtro requestId se ejecuta antes
  de Security para cubrir también denegaciones. Una octava prueba levanta HTTP
  real y verifica 403, no-store, requestId y rechazo 401 de `/error` directo.

## No verificado / no implementado aún

- GitHub Actions en remoto: repositorios nuevos no accesibles por el conector
  (404). No se crearon repos remotos, no se hizo push ni se publicaron imágenes.
- Caddy/Tailscale con certificados reales, puertos/ACL en Debian y PRE/PRO real.
  Las plantillas están desactivadas; no se modificó infraestructura del propietario.
- Flujos de usuario/ADMIN, aislamiento HTTP de recursos fitness, SMTP, IA real,
  presupuesto concurrente, offline/IndexedDB, métricas/DST, privacidad y backup
  cifrado externo con restauración y reaplicación de supresiones. Corresponden a
  fases 2–9; ver requirements-matrix.md y la especificación completa.
- El esquema inicial y su test de integridad no prueban autorización de todas
  las funciones futuras. No hay pantallas privadas simuladas ni datos demo.

Siguiente fase: identidad y administración, con bootstrap interactivo sin password
predeterminado, Argon2id, tokens de un solo uso, outbox, Spring Session revocable,
CSRF y límites persistentes, autorización y protección concurrente del último ADMIN.

## Imágenes finales locales

- Backend: `sha256:aa9fbca5ab6ea9249dba814d4b4038f3a9af0bcda87b5d2679e1a581e5f7053a`, usuario `10001:10001`.
- Frontend: `sha256:3716e2a9b4fc3b9f8b77172c90e9c958937dabc1a5b7cdba6bf866d87103abb2`, usuario `101:101`.

Son identificadores de imágenes locales, no manifiestos GHCR publicados.
Las etiquetas `gymtrackingai-api:dev` y `gymtrackingai-spa:dev` apuntan a ellas.
Solo para reproducir fase 1 con fuentes/Compose de esa revisión, podía arrancarse
sin repetir builds (para identidad hay que reconstruir):

```sh
docker compose -f app-hub/apps/gymtrackingai/compose.dev.yaml up --no-build -d --wait
```

La interfaz local está en http://localhost:13000; no es una URL pública ni una
vista previa Cloud configurada para el dispositivo del propietario. El único
portal Cloud observado era SSH. No se abrió una vista previa automáticamente.

## Rama feat/seguimiento-fitness

Desde develop se conservaron los commits previos de base e identidad en ambos
consumidores. App Hub incorpora solo el directorio de la aplicación de la rama
anterior y registra los IDs oficiales en resolve-source.yaml. Contrato 1238e2c,
MIC cc54372 y SPA 416db7d. Esta sección actualiza la evidencia histórica previa.

- OpenAPI 0.7.2, verify-contracts.py, validate-catalog.py, validate-compose.py y
  docker compose -f compose.dev.yaml config -q correctos.
- JDK 21, Maven Wrapper, spotless:apply verify correcto. PostgreSQL 17.7 y
  Mailpit en Testcontainers. 22 pruebas y BootstrapCliIT. El catálogo incluye
  denegación de lectura y archivo entre cuentas, también frente a ADMIN.
- npm ci y npm run check correctos. Siete pruebas Vitest. Playwright con Chromium
  local contra Vite, JAR y PostgreSQL recién creado, cuatro casos correctos en
  /estado para escritorio y móvil. Falta el recorrido autenticado de catálogo.
- Imágenes de esta revisión sin reconstruir. El entorno tenía menos de 2 GB
  libres frente a los 10 GB recomendados. Sin despliegue ni cambios en el host.
  No se verificaron CI remota, restauración, reinicio ni proveedores externos.

Siguiente paso de fase 3: implementar perfil y planificación junto al registro
mixto, incluyendo pruebas de aislamiento por propietario. Consultar la matriz
antes de usar esta rama. No está lista para producción.

## Aceptación de fases 1 y 2 y avance de fase 3

Esta sección sustituye el estado de aceptación anterior para MIC 7f784da,
SPA e4d0197 y contrato 02953ac (API 0.4.0). La versión del artefacto sigue
siendo 0.2.0. Entorno de desarrollo aislado, sin despliegue en PRE ni PRO.

- OpenAPI validado con openapi-spec-validator 0.7.2. Copias y hash idénticos.
  Catálogo y Compose validados. PostgreSQL vacío migrado hasta V6.
- Java 21 y Maven Wrapper, 23 pruebas más BootstrapCliIT sin fallos ni omisiones.
  IdentityTest verifica correo real en Mailpit, revocación por suspensión y
  reset, degradación concurrente de administradores, aislamiento entre cuentas
  y rechazo de revisiones obsoletas sin perder los objetivos.
- Node 24, npm ci y npm run check correctos, 7 pruebas Vitest. Lint y tipos
  repetidos tras añadir identity.spec.ts.
- Compose dev con cuatro servicios saludables. Bootstrap CLI desde archivos,
  smoke HTTP por nginx y Playwright en Chromium de escritorio y móvil.
  Los dos recorridos autenticados abren y cierran el registro desde ADMIN,
  verifican el correo, guardan perfil y objetivo, recargan, crean y archivan
  un ejercicio privado y recuperan el acceso por Mailpit. Comprueban el 401
  de la sesión anterior y el acceso con la nueva contraseña.
- Por espacio en disco se construyó la imagen SPA con dist compilado en el
  host y la etapa final de nginx del Dockerfile. Se corrigieron los permisos
  de lectura de los estáticos y se reforzó smoke.py para detectar errores al
  servir el HTML. Después de liberar espacio pasó también el build multietapa completo de la SPA.
  Los cuatro casos de estado, accesibilidad y teclado pasaron en Chromium.
- Fase 3 parcial. Cada cuenta puede definir hasta 20 objetivos numéricos,
  con tipo, periodo, valor y unidad. Siguen pendientes la planificación,
  el registro mixto y las preferencias de notificación e IA.

## Fase 3 y primera parte de la fase 4

Revisiones MIC 6153e9c, SPA b7fae8b y contrato 5fcf7be (OpenAPI 0.5.0).
Esta sección sustituye el estado anterior del registro deportivo.

- V7 aplicada sobre PostgreSQL 17.7 de prueba. Maven Wrapper con JDK 21,
  24 pruebas más BootstrapCliIT, sin fallos ni omisiones. Se verifican acceso
  entre cuentas y ADMIN, reenvío idempotente, rechazo de revisión antigua,
  validación de finalización, traslado de plan e independencia de plantilla.
- SPA con Node 24, npm run check, diez pruebas Vitest, tipos, lint, contrato
  generado y compilación PWA. OpenAPI, SHA-256, catálogo y Compose validados.
- Chromium en escritorio y móvil con Vite, JAR, PostgreSQL y Mailpit locales.
  El recorrido de entrenamiento prueba crear y editar un ejercicio personalizado,
  planificar, registrar fuerza con carga cero, recuperar temporizador y notas
  tras cerrar sin red y reabrir con red, añadir spinning y campos personalizados,
  completar, modificar la plantilla y duplicar con otras repeticiones.
  Otra prueba provoca una edición simultánea y comprueba la copia independiente.
- El alcance pendiente de sincronización está en [Entrenamientos](training.md).
  No se ha desplegado esta revisión en PRE ni PRO.

Ejecución conjunta final en ambas vistas con un único worker, diez casos
Playwright correctos de diez. Incluye dos de identidad y perfil, cuatro de
estado y accesibilidad y cuatro de entrenamiento y conflicto. La recuperación
sin conexión se probó cerrando la pestaña y recuperando la red antes de volver
a abrir la aplicación. No acredita arranque sin red.

## Fase 4

Build PWA con Vite preview, JAR, PostgreSQL y Mailpit locales. Se verificaron
en Chromium de escritorio y emulación móvil el arranque en frío sin red,
edición y reapertura de IndexedDB sin red, reenvío tras perder la respuesta de
finalización, conflicto entre pestañas, limpieza al cerrar sesión y cambio
de cuenta tras expirar la sesión. La prueba de pérdida intercepta el PUT
después del commit con service worker bloqueado. La prueba sin red usa el
service worker real. Las comprobaciones se ejecutaron por grupos en bases
de prueba aisladas por los límites de acceso, sin modificar esos límites.

## Fase 5 y diseño de la SPA

El contrato 0.6.0 se validó con openapi-spec-validator y verify-contracts.py.
El backend pasó 29 pruebas de Surefire y una de Failsafe, con PostgreSQL real.
La SPA pasó 12 pruebas de Vitest. Las pruebas de gráficas distinguen un cero
de un hueco y descartan comparaciones de cardio fuera de los límites.

En Chromium de escritorio y emulación móvil pasaron los 14 casos de estado,
entrenamiento, PWA y progreso en una base aislada con un único worker.
progress.spec.ts registra una serie de seis repeticiones con 100 kg.
Comprueba 120 kg estimados, cumplimiento congelado en 50 al pasar de dos
a cuatro series previstas y 25 tras recalcular. Comprueba también el cambio
de fuerza relativa de 1,6 a 2 al corregir 75 kg a 60 kg, la retirada del
indicador al borrar el peso, recuperación y cambios en marcas tras corregir
o descartar la sesión. Usar una base nueva para evitar planes del mismo día.

## CI transversal de fase 9

GymTrackingAI integration ejecuta el contrato, las comprobaciones de release,
Maven, la SPA y sus dos imágenes, Playwright en escritorio y móvil con
PostgreSQL y Mailpit efímeros y el recorrido de entrega con restauración GPG.
El artefacto conserva los SHA, el estado y la duración de la restauración
de laboratorio. Los escaneos guardan su salida estructurada en el runner.
La prueba específica de privacidad con fixture Vite y la réplica real
de supresiones tienen requisitos propios descritos en privacidad.md.
Los resultados de cada ejecución están asociados a la PR de app-hub.
El cronómetro del ensayo integral mide copia y restauración en laboratorio.
El RPO/RTO en destino requiere un simulacro aparte y una copia externa real.

Trivy detectó cuatro avisos altos o críticos en Bouncy Castle 1.83
(CVE-2025-14813, CVE-2026-8763, CVE-2026-13506 y CVE-2026-5598).
MIC actualizó el proveedor a 1.85. El escaneo directo sustituye el endpoint
de comparación de GitHub, que devolvió HTTP 403 en ambos repositorios.

### Resultado del ensayo transversal del 17 de diciembre de 2026

[GitHub Actions 50170782336](https://github.com/xabierscs-developer/app-hub/actions/runs/50170782336)
verificó MIC 199352c, SPA 12d7a41 y app-hub 1640eb4. Pasaron 40 casos Surefire,
BootstrapCliIT, 15 casos Vitest y ocho casos Playwright por cada proyecto de
escritorio y móvil. La prueba de privacidad que requiere su fixture Vite se
omitió en ambos proyectos. El ensayo integral pasó los 12 pasos con el fixture local
y los proveedores simulados, con reinicio del MIC y recuperación
cifrada. El tramo entre el inicio de la copia y la comprobación SQL de la base
aislada duró cuatro segundos. Los tres escaneos terminaron correctamente.
