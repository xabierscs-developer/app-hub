# Decisiones técnicas

## ADR-001 · Distribución entre repositorios

Se mantienen repositorios hermanos `mic-gymtrackingai` (monolito modular Java),
`spa-gymtrackingai` (React) y `app-hub/apps/gymtrackingai` (contrato canónico,
especificación, Compose y documentación transversal). El prefijo mic sigue la
convención existente; no implica dividir el dominio en microservicios.

El árbol `frontend/backend` de la especificación se adapta a los repositorios
hermanos solicitados. El contrato se copia en ambos proyectos para que sus builds
sean autocontenidos; SHA-256, generación TypeScript y una prueba de mapeos Spring
detectan divergencias. `scripts/verify-contracts.py` comprueba las tres copias.

## ADR-002 · Herramientas y versiones

Java 21 LTS, Spring Boot **4.2.0**, Maven **3.9.11**, PostgreSQL **17.7**.
Los POM reales de mic-finance y mic-appadministration usan 4.2.0 aunque sus README
mencionan 3.5. Se usa la versión real y se verifica su compatibilidad con Java 21.

Node **24.22.3**, React **19.3.1**, Vite **8.4.4**, TypeScript **5.9.3**.
Las versiones exactas restantes están en package.json y package-lock.json;
no se usan rangos flotantes ni snapshots. La versión TypeScript 5.9.3 respeta
el peer range de typescript-eslint. ESLint 10 evita iniciar un proyecto nuevo
con la rama 9 sin soporte. Maven Wrapper valida SHA-256 de su distribución.
Las imágenes base y auxiliares se fijan por digest.

## ADR-003 · Persistencia e identidad

PostgreSQL, Flyway incremental, JPA con `ddl-auto=validate`, sesiones Spring
JDBC. Se siguen los requisitos explícitos del proyecto en lugar de copiar
SQLite/JDBC/manual sessions de las aplicaciones anteriores. No se exponen
entidades JPA como DTO. La fase 1 crea el esquema; no implementa aún los casos
de uso ni repositorios de dominio. Los siguientes módulos se añaden con migraciones.

UUID, timestamptz, decimales y revisión optimista. Claves compuestas de propietario
en recursos anidados. Estas constraints son defensa adicional: no reemplazan
la autorización por usuario en cada consulta de las fases siguientes.

## ADR-004 · Despliegue privado y sin activación automática

La plataforma real es Debian + Docker Compose + Caddy + tailnet, GHCR por digest,
executor con catálogo y entornos PRE/PRO. Se conserva esa estructura. Las redes
back son internas; la API y PostgreSQL no publican puertos en producción.
Nginx sirve React y `/api/v1` bajo el mismo origen; bloquea Actuator.
El upstream usa el alias exclusivo `gymtrackingai-api-${ENV}` en front, siguiendo
la corrección d7c15f6 de la plataforma, para evitar colisiones con `app` en edge.
La plantilla Prometheus requiere incorporar el monitor a la red front explícitamente.

Caddy se reutiliza desde el edge existente. Se entregan sitios `.caddy.example`
y un override de puertos **10443/10444**, sin activarlos ni modificar firewall,
Tailscale, host, autostart o PRO_APPS. Ambos entornos quedan `autostart: false`
hasta completar las puertas de aceptación. PRE y PRO usan cookies distintas.

No se añaden workflows de publicación o despliegue automático: la CI solo
verifica. El operador podrá conectar los reutilizables de app-hub cuando el
producto esté preparado y la publicación se haya autorizado.

## ADR-005 · Seguridad y disponibilidad de la base

Registro e IA cerrados. No hay usuario/password generado por Spring, endpoint de
bootstrap, claves IA, simuladores ni datos demo. La única ruta pública de negocio
es `/api/v1/system/info`. Las demás rutas se deniegan por defecto y CSRF permanece
activo. La pantalla inicial comunica el estado real de la implementación.

La PWA solo precachea el shell y assets; `/api`, Actuator y exportaciones no se
cachean. Offline de borradores y aislamiento IndexedDB requieren la fase 4.
No hay tokens en localStorage. La apariencia no almacena datos privados.

Los logs HTTP de nginx y los de las plantillas Caddy se desactivan para evitar
registrar futuros tokens de recuperación en URLs. Los logs de aplicación son
estructurados con requestId generado por el servidor, sin cuerpos ni cabeceras.

## ADR-006 · Alcance de las migraciones iniciales

V1: identidad, preferencias, medidas, auditoría, rate limit, ajustes y Spring Session.
V2: catálogo, rutinas, planificación, entrenamiento y cola idempotente/conflictos.
V3: ajustes IA desactivados, contratos de jobs y outbox cifrado.
V4: ocho ejercicios globales, sin usuarios ni historiales.

El esquema es inicial: métricas, ledger/presupuestos, conversaciones, exportación,
supresiones y sus comportamientos se implementan en sus fases. La presencia de
tablas no se considera implementación de funcionalidades.

## ADR-007 · Sesiones, revisiones y planificación

- Las escrituras de plantillas, calendario y sesiones tienen rutas separadas.
  GET /api/v1/training reúne los tres grupos del propietario en una lectura.
  La aplicación se dirige a pocas cuentas. Antes de acumular historiales
  grandes habrá que paginar esta lectura y medir el coste de las instantáneas.
- V7 conserva en cada cabecera el documento del editor, incluidos los valores
  incompletos de borradores. La misma transacción reemplaza los elementos y
  las series válidas en las tablas relacionales. La posición determina el
  orden. No usar los UUID de las filas hijas como identificadores estables
  entre revisiones. Al completar se bloquean las modificaciones posteriores.
- El servidor obtiene la identidad de la sesión. accountId sirve únicamente
  para rechazar una cola que pertenece a otra cuenta. Un bloqueo por usuario
  serializa comprobación de revisión, hash, escritura y respuesta idempotente.
- Cada edición local usa un espacio de trabajo de IndexedDB. El temporizador
  conserva su instante de fin y se recalcula al abrir el editor. Los valores
  del entrenamiento usan unidades explícitas. La conversión de medidas del
  perfil físico y las fórmulas de progreso pertenecen a la fase 5.
