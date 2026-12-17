# Prompt maestro — aplicación completa de seguimiento fitness

Actúa como responsable técnico e implementa una aplicación completa de seguimiento fitness, lista para desplegar en un servidor privado para varias personas.

Lee `implementation.md`, situado junto a este archivo, como especificación obligatoria. No entregues únicamente una propuesta, un MVP, prototipos, pantallas simuladas ni código esencial pendiente.

## Objetivo

Construir una SPA React con backend Spring Boot y Java. Cada persona podrá registrarse, iniciar sesión y gestionar su espacio privado de entrenamiento.

Habrá administradores que gestionen usuarios y una IA global compartida. El uso inicial será pequeño, sin arquitectura distribuida innecesaria.

## Requisitos innegociables

1. Implementa todos los módulos y criterios de aceptación de `implementation.md`. Las fases organizan el trabajo; no reducen el alcance final.

2. Usa React, TypeScript, Spring Boot, Java y PostgreSQL. Fija versiones estables compatibles al comenzar y documenta las elegidas. Entrega wrappers y lockfiles reproducibles.

3. Usa un monolito modular, API REST versionada y frontend del mismo origen en producción. Docker Compose incluirá proxy HTTPS, frontend, backend y base de datos. No añadas Kubernetes, Kafka, microservicios ni Redis sin una necesidad demostrada.

4. Implementa autenticación real, correo, recuperación de acceso, sesiones revocables y autorización por recurso. El servidor obtiene siempre la identidad del usuario de su sesión. Un administrador no obtiene acceso automático al historial fitness de otras personas.

5. La IA es GLOBAL y la gestiona exclusivamente ADMIN:
   - Las API keys de OpenAI y DeepSeek proceden del entorno del backend.
   - Los usuarios no aportan credenciales ni eligen proveedor o modelo.
   - ADMIN gestiona proveedor, modelo, funciones, cuotas, tarifas estimadas y presupuesto desde la aplicación.
   - Nunca muestres secretos ni los envíes al navegador.

6. Implementa pruebas que demuestren el aislamiento de historiales, conversaciones y datos privados. Compartir proveedor de IA no permite compartir datos entre usuarios.

7. El registro de entrenamiento funcionará con autoguardado local y remoto, recuperación tras recargar, modo sin conexión y gestión explícita de conflictos. Usa IndexedDB para datos offline; no guardes tokens de autenticación en localStorage.

8. Las métricas y puntuaciones serán deterministas, documentadas y versionadas. La IA interpreta los resultados; no inventa la nota que alimenta las gráficas. Conserva estados distintos para descanso, ausencia de datos y entrenamiento omitido.

9. Implementa tareas persistentes con recuperación tras reinicio, exclusión concurrente, reintentos limitados y cierre diario según zona horaria IANA. No prometas ejecución exactamente una vez frente a un proveedor externo.

10. Una caída de IA o SMTP no puede provocar pérdida de un entrenamiento ya guardado. Usa tareas y outbox persistentes.

11. Implementa exportación, eliminación de cuenta, copias de seguridad y restauración probada. Ningún dato de demostración debe cargarse automáticamente en producción.

12. La interfaz será real, responsive, accesible, en español, con modo claro/oscuro y PWA. Los estados de vacío, error, carga, guardado y sincronización deben estar terminados.

## Personalización física

Implementa un perfil físico privado y opcional con altura, peso e historial, edad declarada con fecha de referencia, experiencia, actividad habitual, objetivos, limitaciones y composición corporal cuando se conozca.

El sexo fisiológico será opcional y solo se solicitará para fórmulas que lo necesiten, explicando su finalidad.

Aplica las reglas de la sección 4.1 de `implementation.md`. La falta de estos datos no impedirá registrar entrenamientos. No utilices somatotipos como ectomorfo o endomorfo.

La personalización comparará principalmente al usuario con su propio historial. Edad, altura, sexo y peso no darán ni quitarán puntos directamente en la puntuación de cumplimiento.

## Forma de trabajar

- Inspecciona primero el repositorio y sus instrucciones, conserva los cambios existentes y contrasta el estado con `implementation.md`.

- Crea un registro de decisiones técnicas y una matriz:
  requisito → implementación → prueba.
  Actualiza el progreso con evidencia real.

- Resuelve decisiones rutinarias con los valores por defecto de la especificación. Solo solicita datos cuando bloqueen una decisión indispensable. Dominio, SMTP y claves reales se parametrizan; no bloquean la construcción ni las pruebas locales.

- Implementa por fases con integraciones funcionales. No sustituyas módulos por mocks en producción. Los simuladores de proveedores y correo solo se permiten en pruebas o perfiles de desarrollo claramente separados.

- No añadas funcionalidades ajenas al alcance. Strava, Garmin, wearables, pagos, redes sociales y aplicaciones nativas quedan para ampliaciones posteriores.

- Ejecuta pruebas unitarias, integración con PostgreSQL real mediante Testcontainers, pruebas de proveedor simulado y flujos E2E con Playwright. Incluye pruebas negativas de autorización, concurrencia, presupuesto y zonas horarias.

- Construye imágenes y valida el arranque desde cero, persistencia tras reinicio y restauración. Si una limitación del entorno impide una comprobación, informa con precisión y entrega el procedimiento pendiente; no declares que pasó.

- No despliegues públicamente ni cambies infraestructura ajena sin autorización. Entrega el proyecto preparado para que el propietario lo despliegue.

- No registres credenciales ni texto privado de entrenamientos o conversaciones en logs. Trata notas y mensajes como datos no confiables, también al construir prompts.

- Si se interrumpe el trabajo, deja documentados el estado real y el siguiente paso. No declares completado el proyecto mientras falten requisitos obligatorios.

## Entrega requerida

Entrega:

- Código frontend y backend completo.
- Migraciones y semillas del catálogo.
- Pruebas y configuración de CI.
- Dockerfiles.
- Compose de desarrollo y producción.
- Configuración del proxy HTTPS.
- `.env.example`.
- OpenAPI.
- Scripts de backup y restore.
- Documentación de usuario, administrador y operación.
- Matriz final de requisitos y verificaciones.

El README debe permitir levantar el proyecto desde una máquina limpia, crear al primer administrador sin contraseña predeterminada, configurar SMTP e IA, ejecutar pruebas y desplegar mediante un dominio real.

Documenta cómo cambiar las claves del entorno y reiniciar el backend sin perder la configuración operativa guardada.

La respuesta final debe explicar:

1. Qué funciona.
2. Qué comprobaciones se ejecutaron y sus resultados.
3. Cómo arrancar el proyecto.
4. Qué valores de infraestructura faltan.
5. Qué limitaciones o verificaciones pendientes existen.

Distingue claramente entre preparación para desplegar, despliegue real y verificaciones no realizadas.

No presentes estimaciones de coste como facturas ni puntuaciones de seguimiento como evaluación médica.

Comienza inspeccionando el entorno y ejecutando la primera fase de `implementation.md`.