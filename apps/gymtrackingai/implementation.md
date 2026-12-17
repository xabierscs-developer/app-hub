# Plan de implementación — seguimiento fitness multiusuario

## Estado de implementación

**8 de 10 fases cumplen los criterios de aceptación de la sección 13 en la rama de trabajo.** Las tres PR siguen abiertas hacia `develop`. La demostración de la sección 15 pasó en laboratorio. Quedan la validación en destino de la fase 9 y el rediseño de la fase 10. El recuento de fases no estima el esfuerzo restante.

| Repositorio y PR | Revisión comprobada | Alcance implementado |
| --- | --- | --- |
| [mic-gymtrackingai #2](https://github.com/xabierscs-developer/mic-gymtrackingai/pull/2) | `f904906` | API privada, identidad y administración, perfil, catálogo, planificación, sesiones y métricas. IA con reservas y conciliación. PostgreSQL con Flyway V1–V11, trabajos persistentes, exportaciones, avisos, purga, secretos por archivo y entorno E2E de pruebas. |
| [spa-gymtrackingai #2](https://github.com/xabierscs-developer/spa-gymtrackingai/pull/2) | `768fbb2` | Interfaz Awesomic, entrenamiento y PWA sin conexión, historial, medidas, recuperación y gráficas. Informes, chat, panel ADMIN y gestión de trabajos, privacidad, avisos y recorrido de entrega. Cosmica usa la alternativa del sistema cuando no está instalada. |
| [app-hub #13](https://github.com/xabierscs-developer/app-hub/pull/13) | `fc07ece` antes de esta revisión documental | Contrato OpenAPI 0.9.0, verificación de copias, Compose de desarrollo y plantillas PRE/PRO, guías y simulacro de recuperación cifrada. |

Al iniciar la fase 9, las ocho comprobaciones de CI eran correctas en MIC 7c759dd, SPA d09a414 y app-hub a21d201. El [registro de verificaciones](docs/verification.md) distingue la cobertura por fase de la validación en destino pendiente.

| Fase | Estado | Evidencia o siguiente entrega |
| --- | --- | --- |
| 1. Base y contratos | Completa | Arranque, migraciones en PostgreSQL vacío, salud, builds y copias de OpenAPI verificadas. |
| 2. Identidad y administración | Completa | Registro y recuperación con Mailpit, revocación, aislamiento y último ADMIN concurrente. |
| 3. Catálogo, planificación y registro | Completa | Perfil, rutinas y calendario, fuerza, spinning y actividad personalizada con histórico independiente de las plantillas. |
| 4. Autoguardado y offline | Completa | Arranque sin red, recuperación, respuesta perdida tras guardar, conflictos entre pestañas y separación por cuenta. |
| 5. Métricas y progreso | Completa | Fórmulas, conversiones, récords, cobertura, descansos, correcciones y recálculo explícito de objetivos. |
| 6. IA y gasto | Completa | [IA y gasto](docs/ai.md), dos adaptadores con fixtures HTTP, consentimiento, reservas, informes y chat. Sin llamadas reales. |
| 7. Trabajos y correo | Completa | [Trabajos, cierres y correo](docs/jobs.md), recuperación tras reinicio, cambios de hora y reintentos controlados. |
| 8. Privacidad y experiencia | Completa | [Exportación, avisos, bajas y restauración](docs/privacy.md). Pruebas de aislamiento, limpieza, teclado y móvil. |
| 9. Producción | Parcial | Recorrido de 12 pasos y restauración en laboratorio. CI transversal preparada. Falta validar la [operación en destino](docs/operations.md). |
| 10. Diseño y experiencia de uso | Planificada | Sistema visual compartido, inicio, navegación móvil y revisión de todas las pantallas antes del despliegue definitivo. |

Consulta la [matriz de requisitos](docs/requirements-matrix.md), el [registro de verificaciones](docs/verification.md), la [guía de identidad](docs/identity-operations.md), la [guía de entrenamiento](docs/training.md) y las [reglas de progreso](docs/progress.md).

### Próxima entrega

Prioridad de desarrollo: fase 10. Empezar por los componentes compartidos y validar el registro de un entrenamiento en móvil antes de extender los cambios al resto de la SPA. Puede avanzar mientras se prepara la infraestructura.

Fase 9. Pendientes publicación por digest, despliegue limpio autorizado, HTTPS y SMTP en destino, réplica externa de bajas, copias externas y medición de RPO/RTO con volumen representativo.

## 1. Contrato de alcance

Este documento define un proyecto completo, no un MVP. Todas las fases son obligatorias.

La aplicación se alojará en un servidor privado para pocas personas, con registro configurable, espacio privado por cuenta, administración central y análisis con IA global.

### Incluido

- Registro, login, recuperación de acceso y gestión de sesiones.
- Usuarios normales y administradores.
- Gestión administrativa de cuentas.
- Registro de fuerza, peso libre, máquinas, cardio, spinning, movilidad, yoga y actividades personalizadas.
- Rutinas, planificación y calendario.
- Autoguardado local y remoto.
- Funcionamiento offline para borradores y sincronización.
- Métricas, récords, puntuaciones y gráficas.
- Recuperación, sensaciones y medidas corporales opcionales.
- Análisis y chat con IA.
- IA global configurada por ADMIN.
- Cierre diario y resumen semanal.
- Exportación y eliminación de datos.
- Despliegue, backups, restauración y documentación.

### Fuera del alcance de esta entrega

- Integraciones con wearables, Strava o Garmin.
- Pagos y suscripciones.
- Funciones sociales.
- Nutrición completa.
- Diagnóstico médico.
- Aplicaciones móviles nativas.

Estas ampliaciones no condicionan la entrega del proyecto.

### Valores iniciales

- Idioma español, con estructura preparada para traducciones.
- Sistema métrico con alternativa imperial.
- Semana iniciada en lunes, configurable.
- Zona horaria confirmada durante onboarding.
- Registro público inicialmente cerrado y activable por ADMIN.
- IA y envíos automáticos al proveedor requieren configuración explícita.
- Cada usuario conoce qué datos se envían y puede desactivar su análisis automático.

## 2. Arquitectura y herramientas

### Frontend

- React y TypeScript.
- Vite.
- React Router.
- TanStack Query.
- React Hook Form y Zod.
- Recharts.
- Componentes accesibles y estilos consistentes.
- IndexedDB mediante Dexie.
- Service worker mediante una integración PWA mantenida.

### Backend

- Java 21 LTS.
- Versión estable y soportada de Spring Boot compatible.
- Maven Wrapper.
- Spring MVC.
- Spring Security.
- Bean Validation.
- Spring Data JPA.
- Spring Session JDBC.
- Spring Boot Actuator.
- Cliente HTTP con timeouts para proveedores de IA.

No utilizar dependencias snapshot.

### Persistencia y servicios

- PostgreSQL.
- Flyway para migraciones.
- Datos operativos, sesiones y trabajos persistentes en PostgreSQL.
- SMTP con outbox persistente.
- Mailpit exclusivamente para desarrollo.
- Adaptadores independientes para OpenAI y DeepSeek.

### Producción

- Caddy como proxy HTTPS.
- Contenedor de archivos estáticos React.
- Backend.
- PostgreSQL.
- Frontend y API bajo el mismo origen.
- API bajo `/api/v1`.
- Solo el proxy expone puertos públicos.
- Backend y base de datos permanecen en la red interna.

### Pruebas y calidad

- Vitest y Testing Library.
- JUnit y Spring Boot Test.
- Testcontainers con PostgreSQL.
- Playwright.
- ESLint.
- Comprobaciones de formato Java.
- CI portable mediante scripts.
- Workflow de GitHub Actions de referencia.

Fijar versiones de dependencias e imágenes. Entregar lockfile del frontend y Maven Wrapper. Resolver incompatibilidades antes de desarrollar módulos.

### Estructura esperada

```text
frontend/
backend/
  src/main/java/.../
    identity/
    admin/
    profile/
    catalog/
    planning/
    training/
    metrics/
    recovery/
    ai/
    jobs/
    notifications/
    privacy/
    shared/
infra/
  caddy/
  compose/
scripts/
docs/
  architecture/
  api/
  security/
  operations/
  user-guide/
.github/workflows/
.env.example
README.md
implementation.md
```

Usar un monolito modular.

Cada módulo separará controladores, casos de uso, dominio y persistencia de forma proporcionada.

Las entidades JPA no se expondrán directamente como respuestas API.

OpenAPI documentará DTO, errores, seguridad y paginación.

No introducir microservicios, Kafka, Kubernetes o Redis sin una necesidad demostrada.

## 3. Identidad, permisos y aislamiento

### Roles y estados

Roles:

- USER.
- ADMIN.

ADMIN podrá utilizar también su propio espacio fitness.

Estados de cuenta:

- PENDING_VERIFICATION.
- ACTIVE.
- SUSPENDED.
- DELETION_PENDING.

Email normalizado y único.

Contraseñas mediante Argon2id parametrizado y revisado frente al entorno objetivo.

### Flujos de usuario

- Registro.
- Verificación de correo.
- Reenvío limitado de verificación.
- Login.
- Logout.
- Recuperación de contraseña.
- Cambio de contraseña.
- Consulta de sesiones abiertas.
- Revocación de una sesión.
- Cierre de todas las sesiones.
- Eliminación de cuenta.

Los tokens de verificación y recuperación serán aleatorios, de un solo uso, almacenados como hash y con caducidad.

Restablecer contraseña invalidará las sesiones anteriores.

Las respuestas de recuperación no revelarán si existe una cuenta.

### Sesiones

Utilizar sesiones de Spring Security persistidas mediante Spring Session JDBC.

Cookies:

- HttpOnly.
- Secure en producción.
- SameSite=Lax.
- Duración y expiración documentadas.

Protección CSRF en las mutaciones autenticadas.

No almacenar tokens de autenticación en localStorage.

### Administración de usuarios

ADMIN podrá:

- Crear o invitar usuarios.
- Buscar y paginar cuentas.
- Suspender y reactivar.
- Cambiar roles.
- Enviar un enlace de restablecimiento.
- Revocar sesiones.
- Solicitar eliminación de cuenta.
- Abrir o cerrar el registro público.

No podrá consultar contraseñas.

Suspensión y cambio de rol tendrán efecto en la siguiente petición autenticada. Se cancelarán trabajos pendientes cuando corresponda.

No se permitirá eliminar, suspender o degradar al último administrador activo.

La regla del último ADMIN se comprobará bajo transacción y bloqueo para resistir operaciones simultáneas.

Las acciones sensibles requerirán reautenticación reciente y confirmación de acción en interfaz.

### Primer administrador

Entregar un comando de bootstrap de un solo uso ejecutado por el operador.

Email y contraseña se leerán interactivamente o mediante archivo secreto.

No habrá:

- Contraseña predeterminada.
- Endpoint público de bootstrap.
- Promoción automática de usuarios existentes.

Documentar recuperación administrativa desde el servidor.

### Aislamiento

Todos los recursos privados tendrán `user_id`.

Las consultas se acotarán al usuario autenticado.

No aceptar un `userId` del navegador como autorización.

Validar también:

- Relaciones anidadas.
- Exportaciones.
- Trabajos.
- Conversaciones.
- Informes.
- Ejercicios privados.
- Rutinas y plantillas.

Responder 404 ante recursos ajenos.

ADMIN verá metadatos de cuenta y consumo de IA, pero no entrenamientos ni conversaciones ajenos.

Separar los endpoints administrativos.

### Protección adicional

- Rate limiting consistente para login, registro, reset, chat y pruebas de proveedor.
- CORS cerrado al mismo origen en producción.
- Orígenes locales explícitos en desarrollo.
- Límites de longitud y tamaño de carga.
- Contenido de usuario escapado.
- Markdown de IA sanitizado, sin HTML arbitrario.

### Auditoría

Registrar:

- Actor.
- Acción.
- Objetivo.
- Fecha.
- Resultado.

No incluir secretos ni contenido fitness en la auditoría.

## 4. Perfil, catálogo y planificación

### Perfil

- Nombre visible.
- Zona horaria IANA.
- Unidades.
- Inicio de semana.
- Objetivos.
- Experiencia.
- Equipo disponible.
- Preferencias de notificación e IA.

Datos opcionales:

- Peso corporal.
- Sueño.
- Fatiga.
- Molestias.
- Frecuencia cardiaca.
- Sensaciones.

No exigir fecha de nacimiento ni datos que no se necesiten.

### Objetivos

Permitir objetivos de:

- Fuerza.
- Resistencia.
- Movilidad.
- Actividad general.

Los objetivos numéricos tendrán periodo, valor y unidad.

El peso corporal será una serie independiente opcional. No asumir que reducirlo siempre es una mejora.

### Catálogo de ejercicios

- Catálogo global mantenido por ADMIN.
- Catálogo privado por usuario.
- Búsqueda y filtros por modalidad, grupo muscular y equipo.
- Archivo de ejercicios usados.
- Snapshot histórico de nombre, esquema de campos y unidades.

Editar o archivar un ejercicio no romperá entrenamientos anteriores.

### Campos por modalidad

| Modalidad | Campos admitidos |
| --- | --- |
| Fuerza | Series, repeticiones, carga externa, calentamiento/trabajo, descanso, RPE o RIR, unilateralidad, peso corporal o asistencia |
| Cardio | Duración, distancia, ritmo/velocidad derivados, frecuencia cardiaca media/máxima, desnivel y calorías estimadas |
| Spinning | Duración, potencia, cadencia, resistencia, frecuencia cardiaca, calorías estimadas y distancia opcional |
| Movilidad/yoga | Duración, bloques o posturas, zona corporal, esfuerzo y notas |
| Personalizada | Campos numéricos, texto breve, opción y booleano, con unidades y rangos |

No imponer campos de modalidades distintas.

La carga externa cero será válida para ejercicios sin lastre.

Asistencia y peso corporal tendrán semánticas distintas; no usar pesos negativos sin interpretación definida.

La resistencia de bicicletas diferentes no se comparará sin identificar equipo y escala.

Las calorías se etiquetarán como estimación y conservarán su origen cuando corresponda.

Los esquemas de campos personalizados estarán versionados.

### Rutinas y planificación

- Rutinas con ejercicios ordenados.
- Objetivos de series, repeticiones o tiempo.
- Descansos.
- Notas.
- Duplicación.
- Archivo.
- Inicio desde plantilla.
- Calendario semanal.
- Entrenamientos previstos.
- Descansos.
- Reprogramación.

Editar una plantilla no modificará los registros históricos.

### 4.1. Perfil físico y personalización

#### Datos admitidos

Todos serán opcionales, privados y editables por su propietario:

- Altura, unidad y fecha de medición.
- Peso corporal con historial fechado.
- Edad declarada en años cumplidos y fecha de referencia, sin exigir fecha de nacimiento.
- Experiencia entrenando.
- Actividad habitual fuera del entrenamiento.
- Objetivos y equipo disponible.
- Limitaciones físicas y molestias.
- Composición corporal conocida, como porcentaje de grasa, indicando fecha, método y origen.
- Sexo fisiológico únicamente para fórmulas que lo requieran, explicando su finalidad y permitiendo omitirlo.

No inferir grasa corporal o estado de salud solo a partir de peso y altura. No utilizar categorías de somatotipo para personalizar recomendaciones.

#### Persistencia y calidad

Extender `user_profiles` y `body_measurements`.

Guardar fecha efectiva, fecha de captura, fuente, unidad original, valor canónico y revisión.

Utilizar kilogramos y centímetros como unidades canónicas, admitiendo conversión desde libras y pulgadas.

Validar valores finitos, unidades y rangos coherentes. Los valores inusuales pero plausibles podrán requerir confirmación.

No sustituir datos ausentes por cero ni usar mediciones futuras en análisis históricos.

La edad declarada conservará su fecha de referencia. No inventar cumpleaños ni actualizar automáticamente una edad exacta; solicitar confirmación periódica.

#### Uso en métricas

Comparar principalmente con el historial del propio usuario, sus objetivos, experiencia y recuperación.

Para fuerza relativa, utilizar el último peso corporal válido anterior o igual a la fecha del entrenamiento, con antigüedad máxima inicial de 30 días.

Mostrar qué medición se utilizó. Si falta un peso suficientemente reciente, omitir el cálculo.

Cada métrica derivada conservará referencias a sus mediciones y fórmula.

Corregir mediciones invalidará los derivados afectados. Recalcular creará otra versión sin sobrescribir informes históricos silenciosamente.

Edad, altura, sexo y peso no modificarán directamente la puntuación de cumplimiento.

No incorporar otras estimaciones fisiológicas sin documentar fórmula, condiciones de validez y limitaciones.

#### Uso en IA

Permitir elegir qué categorías del perfil físico se envían.

No enviar por defecto limitaciones en texto libre ni composición corporal sin selección explícita.

Utilizar información pertinente para la fecha analizada e indicar datos desconocidos o antiguos.

La IA contextualizará recomendaciones sin diagnosticar, inferir características ausentes ni recomendar ignorar dolor.

ADMIN gestiona el servicio global de IA, pero no obtiene acceso al perfil físico de otros usuarios.

#### Interfaz y privacidad

Añadir «Perfil físico» al onboarding y ajustes, permitiendo omitirlo.

Incluir historial y gráficas de medidas con unidades, fechas y origen.

Permitir consultar, corregir, exportar y borrar registros.

El borrado abarcará los derivados almacenados conforme a la política de supresión y retención, sin prometer eliminación retroactiva del proveedor.

#### Criterios de aceptación

- Registrar entrenamientos con perfil físico incompleto.
- Impedir acceso entre usuarios, incluido ADMIN.
- Verificar conversiones kg/lb y cm/pulgadas.
- Manejar edad referenciada sin cumpleaños inventado.
- Rechazar el uso de mediciones futuras.
- Omitir cálculos cuando falten datos vigentes.
- Usar el peso histórico correcto para fuerza relativa.
- Mantener idéntica puntuación de cumplimiento al cambiar únicamente datos físicos.
- Respetar las elecciones de contexto enviado a IA.
- Invalidar derivados afectados por correcciones o borrado.

Incluir estas comprobaciones en las fases de perfil, métricas, IA y privacidad, y en la matriz final de pruebas.

## 5. Sesiones, autoguardado y offline

### Sesiones

Admitir sesiones mixtas.

Guardar:

- Fecha local.
- Instantes UTC.
- Zona horaria de origen.
- Ejercicios.
- Series.
- Medidas.
- Notas.
- Revisión.

Estados:

- DRAFT.
- IN_PROGRESS.
- COMPLETED.
- DISCARDED.

Completar una sesión requerirá validar lo registrado.

Permitir sesiones cortas y ejercicios omitidos identificados.

Incluir:

- Duplicación de entrenamientos.
- Historial por ejercicio.
- Última marca visible al registrar.
- Récords personales.
- Temporizador recuperable tras recargar.

### Autoguardado

- Guardado local inmediato por cambio.
- Guardado remoto con debounce aproximado de un segundo.
- Guardado al navegar o cambiar visibilidad como refuerzo.
- No depender de `beforeunload`.

Estados visibles:

- Guardado local.
- Sincronizando.
- Guardado en servidor.
- Sin conexión.
- Conflicto.
- Error.

### Sincronización

Cada recurso tendrá UUID, revisión y timestamps del servidor.

La cola IndexedDB tendrá `clientMutationId` e idempotencia por usuario.

Los cambios pendientes sobrevivirán al cierre.

El backend confirmará revisión y mutaciones ya aplicadas.

Las escrituras exigirán versión esperada mediante ETag/If-Match.

Los conflictos devolverán 409 con información suficiente para resolverlos.

No sobrescribir silenciosamente.

Permitir:

- Comparar versiones.
- Conservar la versión del servidor.
- Crear copia del borrador local.

### Separación entre cuentas

Bases y claves locales separadas por cuenta.

Al expirar la sesión, detener sincronización hasta reautenticar a la misma cuenta.

El logout explícito avisará si hay pendientes y permitirá sincronizar o exportar antes de limpiar.

Cerrar sesión borrará los datos locales de esa cuenta.

Nunca enviar pendientes de A tras iniciar sesión como B.

No describir IndexedDB como un almacén cifrado. Documentar el uso en dispositivos compartidos.

### PWA

El service worker almacenará shell y assets versionados.

No cacheará:

- Respuestas privadas de API.
- Autenticación.
- Exportaciones.

API privada con `Cache-Control: no-store`.

Offline permitirá editar borradores locales, no autenticar ni consultar información nunca descargada.

Sincronizar al abrir o recuperar conexión.

Background Sync podrá ser una mejora opcional, sin depender de su disponibilidad.

## 6. Métricas, puntuación y gráficas

### Principios

Los cálculos pertenecen al backend.

Guardar:

- Versión de fórmula.
- Entradas.
- Unidades canónicas.
- Revisión de datos.

Habrá gráficas diarias, tendencia semanal, filtros por fechas/modalidad/ejercicio y tabla accesible alternativa.

La ausencia de dato se mostrará como hueco. No interpolarla como si hubiera medición.

### Fuerza

Calcular, cuando corresponda:

- Series de trabajo.
- Repeticiones.
- Carga máxima.
- Volumen.
- 1RM estimado.
- Récords por ejercicio.

Volumen:

`sum(repeticiones × carga externa)`

Aplicarlo solo a ejercicios y registros compatibles.

Estimación Epley:

`1RM = carga × (1 + repeticiones / 30)`

Solo para series de trabajo de 1–10 repeticiones y carga externa positiva.

Etiquetar como estimación.

No mezclar unilateralidad, asistencia o equipos incompatibles.

Fuerza relativa solo cuando exista peso corporal válido y reciente.

### Cardio

- Tiempo.
- Distancia.
- Ritmo.
- Potencia.
- Frecuencia cardiaca.
- Desnivel.

Calcular medias ponderadas cuando corresponda.

No sumar ritmos ni promediar promedios sin ponderación.

Comparar ritmo a pulso similar solo con modalidad y condiciones razonablemente comparables, mostrando limitaciones.

### Movilidad

- Duración.
- Sesiones.
- Adherencia a objetivos registrados.

No inferir rango articular no medido.

### Recuperación

Mostrar evolución de sueño, fatiga, sensaciones y molestias registradas.

No diagnosticar ni recomendar ignorar dolor.

### Separación de gráficas

Habrá dos conceptos distintos:

1. Rendimiento por modalidad o ejercicio.
2. Puntuación diaria de seguimiento.

La puntuación de seguimiento no representa condición física ni mide directamente salud.

### Puntuación v1 de seguimiento

Requiere al menos un objetivo cuantificable para ese día.

Para cada objetivo:

`cumplimiento = min(realizado / objetivo, 1)`

Puntuación:

`round(media(cumplimientos) × 100)`

Reglas:

- Objetivo siempre positivo.
- Métricas y unidades compatibles.
- Series solo de trabajo.
- Duración en segundos.
- Distancia en metros.
- No sumar peso corporal, calorías quemadas o dolor como puntos.
- Superar objetivos no aumenta la nota por encima de 100.
- Mostrar fórmula y cobertura de datos.

Las reglas se guardarán antes del día.

Los cambios posteriores quedarán auditados y marcados como planificación retrospectiva.

El rendimiento conservará unidades y línea base; no convertir modalidades heterogéneas a una supuesta nota universal.

### Estados diarios

- ACTIVITY.
- PLANNED_REST.
- UNPLANNED_REST.
- MISSED_CONFIRMED.
- NO_DATA.

Reglas:

- Los descansos no reciben cero.
- NO_DATA no implica que no hubo ejercicio.
- MISSED_CONFIRMED requiere acción del usuario.
- Un entrenamiento omitido confirmado puntúa 0 solo en adherencia cuando existía un objetivo.
- Actividad sin objetivo produce métricas, pero puntuación nula.
- La tendencia semanal muestra media de días puntuables y cobertura, sin rellenar huecos.

### Revisión histórica

Editar o eliminar datos:

- Recalcula agregados.
- Recalcula récords.
- Incrementa revisión.
- Invalida informes dependientes.

Cambiar objetivos no reescribe puntuaciones históricas.

Una recalculación explícita crea una versión nueva.

## 7. IA global gestionada por ADMIN

### Configuración centralizada

Habrá una configuración para toda la instalación.

OpenAI y DeepSeek tendrán adaptadores reales bajo una interfaz interna común.

Las API keys solo existirán en el entorno del backend.

Nadie introducirá claves personales.

Ni USER ni ADMIN recibirán secretos desde la API.

Cambiar una clave requerirá modificar el secreto del despliegue y recrear o reiniciar el backend.

### Panel ADMIN

Permitirá:

- Consultar si cada proveedor está configurado.
- Probar conexión con coste y límite.
- Seleccionar proveedor y modelo de una lista admitida.
- Activar o desactivar análisis y chat.
- Configurar análisis diario y semanal.
- Fijar tokens máximos.
- Fijar timeout.
- Fijar concurrencia.
- Fijar cuotas diarias por usuario.
- Fijar límite global de instalación.
- Fijar presupuesto mensual estimado.
- Configurar tarifas por modelo.
- Consultar consumo y errores.

Cambios persistidos y auditados con revisión.

No aceptar una URL arbitraria de proveedor desde el panel.

Conservar la configuración anterior si falla la validación.

### Efecto de los cambios

Desactivar IA impide nuevas llamadas y cancela las que no comenzaron.

Una petición ya enviada puede completarse y tener coste.

Cada trabajo conservará snapshot de:

- Proveedor.
- Modelo.
- Versión de prompt.
- Reglas.
- Configuración.
- Revisión de datos.

No conmutar de proveedor silenciosamente por fallos.

### Funciones

1. Análisis de sesión al solicitarlo o completar, según preferencia.
2. Resumen diario.
3. Resumen semanal con evolución y sugerencias.
4. Chat privado con contexto del propio usuario.

El chat tendrá borrado de conversaciones y tamaño limitado de historial.

No modificará rutinas automáticamente ni dispondrá de herramientas administrativas.

### Contexto y privacidad

Enviar métricas agregadas y registros necesarios de un intervalo limitado.

Excluir:

- Email.
- Credenciales.
- Datos innecesarios.
- Notas sensibles salvo selección explícita.

Registrar el aviso y elección del usuario, y permitir revocación.

El historial de chat estará aislado por cuenta y conversación, nunca en una sesión global compartida.

Notas y mensajes son contenido no confiable.

Las instrucciones de sistema serán fijas.

La IA no podrá ejecutar comandos ni consultas arbitrarias.

### Contrato del análisis

Validar contra JSON Schema:

- Versión.
- Resumen.
- Observaciones con referencias a métricas reales.
- Limitaciones.
- Sugerencias.
- Alertas prudentes.

La puntuación y los cálculos se adjuntan desde el backend. El modelo no puede sustituirlos.

Cuando el proveedor no soporte salida estructurada nativa:

- Parsear y validar en backend.
- Permitir como máximo un intento de reparación contabilizado.
- No presentar texto inválido como informe válido.

Guardar proveedor, modelo, versiones, revisión de datos y uso.

No guardar razonamiento interno del modelo.

### Estados

- QUEUED.
- RUNNING.
- SUCCEEDED.
- FAILED.
- STALE.
- SKIPPED.
- UNKNOWN.

UNKNOWN indica resultado de envío incierto.

Mostrar motivo y permitir reintento autorizado.

Una edición marca el informe como STALE y requiere generar otra versión.

Un resultado tardío no podrá reemplazar un informe más reciente.

La falta de IA no bloqueará el registro ni la consulta de entrenamientos.

### Presupuesto

Ledger persistente con:

- Usuario.
- Función.
- Trabajo.
- Proveedor.
- Modelo.
- Tokens.
- Tarifa versionada.
- Coste estimado.
- Resultado.

ADMIN verá consumo agregado y por cuenta sin contenido privado.

USER verá su cuota y disponibilidad.

Reservar cuota y coste máximo estimado en transacción ANTES de llamar al proveedor.

Considerar entrada y máximo de salida.

Usar bloqueo o control de concurrencia para evitar sobreconsumo por carreras.

Si el modelo no tiene tarifas configuradas, no habilitar llamadas.

Cada intento, prueba y reparación consume presupuesto.

Conciliar con usage al terminar.

Conservar reserva prudente ante timeout posterior al envío y mostrar coste incierto.

Presupuesto mensual según UTC.

Cuotas personales según fecha local.

Indicar ambas reglas en interfaz.

Versionar tarifas por modelo y tipo de token relevante.

Al alcanzar un límite:

- Bloquear nuevas llamadas.
- Mantener registro y métricas.
- Mostrar el motivo.

El gasto monetario es estimado, no una garantía de factura. Documentar controles complementarios del proveedor.

### Reintentos

Reintentar:

- 429 respetando Retry-After.
- Errores transitorios conocidos.

Usar backoff, jitter y máximo tres intentos.

No reintentar credenciales o peticiones inválidas.

Timeouts ambiguos quedarán UNKNOWN sin reenvío automático, porque el proveedor podría haber cobrado.

ADMIN podrá consultar metadatos y reintentar con aviso de posible duplicación.

No registrar prompts o respuestas privados en logs operativos.

## 8. Cierre del día y ejecución persistente

### Trabajos

Un barrido periódico consultará próximos cierres.

Clave única de generación:

`usuario + fecha_local + tipo + revisión_datos + versión_reglas`

Trabajos en PostgreSQL con:

- Lease.
- Heartbeat.
- Intentos.
- Próximo intento.
- Recuperación de leases vencidos.

Antes de llamar a IA, revalidar:

- Cuenta activa.
- Preferencias.
- Revisión de datos.
- Cuotas.
- Presupuesto.

### Zonas horarias

Cerrar la fecha local anterior poco después de medianoche.

Calcular el siguiente instante mediante zona IANA y contemplar cambios de horario.

Guardar zona y fecha aplicadas.

Cambios de zona afectarán planificación futura y no duplicarán cierres existentes.

Tras reinicio, recuperar fechas pendientes de usuarios activos de manera acotada y progresiva.

Omitir resúmenes semanales sin datos nuevos, dejando estado y motivo.

### Sesiones a medianoche

Una sesión que cruza medianoche se asignará por defecto al día local de inicio.

No cerrar una sesión en curso porque llegue medianoche.

El informe diario quedará provisional si hay borradores conocidos.

Al sincronizar o completar tarde:

- Incrementar revisión.
- Recalcular métricas.
- Marcar obsoleto el análisis anterior.

El servidor no puede conocer borradores únicamente offline. Reconciliarlos cuando se sincronicen.

### Comportamiento automático

- Si hubo datos y no se pidió análisis, generarlo si está habilitado y autorizado.
- Si no hubo registro, crear NO_DATA y reflejarlo en la gráfica.
- No gastar una llamada solo para inferir inactividad.
- Los descansos pueden resolverse mediante reglas.
- El resumen semanal podrá usar estos estados como contexto.

La unicidad evita duplicados internos, pero no garantiza ejecución exactamente una vez en una API externa.

### Correo y operación

SMTP utilizará outbox persistente, tokens con caducidad y reintentos limitados.

ADMIN verá:

- Estado.
- Próxima ejecución.
- Errores sanitizados.
- Acciones de reintento.

No verá contenido fitness ajeno.

## 9. Modelo de datos y contratos

### Entidades principales

Identidad:

- users.
- user_roles.
- verification_tokens.
- password_reset_tokens.
- Sesiones Spring.
- audit_events.
- rate_limit_buckets.

Preferencias:

- user_profiles.
- user_preferences.
- goals.
- body_measurements.
- recovery_entries.
- privacy_choices.

Ejercicios y planificación:

- exercises.
- exercise_field_schemas.
- routines.
- routine_items.
- planned_days.
- planned_targets.

Registro:

- workout_sessions.
- workout_items.
- workout_sets.
- activity_measurements.
- client_mutations.
- sync_conflicts.

Métricas:

- daily_summaries.
- metric_aggregates.
- personal_records.
- score_versions.

IA:

- global_ai_settings.
- model_tariffs.
- ai_jobs.
- ai_reports.
- conversations.
- messages.
- usage_ledger.
- budget_reservations.

Operación:

- scheduled_jobs.
- email_outbox.
- notifications.
- export_jobs.
- deletion_requests.

### Reglas de persistencia

- UUID como identificadores.
- Instantes UTC.
- Fechas locales donde corresponda.
- Decimales para medidas y dinero.
- Versión optimista.
- Claves foráneas.
- Constraints de rango y unicidad.
- Índices por usuario, fecha y estado.
- Unidad original y valor canónico.

Campos personalizados en JSONB validado contra esquema versionado, sin sustituir el modelo relacional completo.

Las relaciones privadas comprobarán propietario también al persistir.

Migraciones incrementales.

No utilizar `ddl-auto=update` en producción.

Semillas idempotentes solo del catálogo global.

Datos demo únicamente bajo perfil explícito de desarrollo.

### API

Base: `/api/v1`.

| Grupo | Recursos y operaciones |
| --- | --- |
| `/auth` | Registro, verificación, reenvío, login, logout, recuperación, reset y CSRF |
| `/me` | Perfil, preferencias, contraseña, sesiones, exportación y borrado |
| `/exercises` | Catálogo autorizado y ejercicios privados |
| `/routines` | Rutinas y plantillas |
| `/plans` | Calendario y objetivos planificados |
| `/workouts` | Sesiones, ejercicios, series, completar, duplicar y mutaciones idempotentes |
| `/recovery` | Recuperación y sensaciones |
| `/measurements` | Medidas personales |
| `/goals` | Objetivos |
| `/metrics` | Series temporales y récords |
| `/daily-summaries` | Puntuaciones y estados diarios |
| `/ai` | Informes, generación, conversaciones y mensajes |
| `/notifications` | Avisos y lectura |
| `/admin/users` | Gestión de cuentas |
| `/admin/settings` | Registro público y ajustes generales |
| `/admin/ai` | Proveedores, modelos, prueba y límites |
| `/admin/usage` | Consumo |
| `/admin/jobs` | Trabajos |
| `/admin/audit` | Auditoría |

Documentar cada ruta final, método, DTO y permiso en OpenAPI.

Paginación y ordenación con máximos.

Errores RFC 9457 con:

- Código estable.
- Campos inválidos.
- requestId.
- Sin trazas internas.

Estados HTTP:

- 401: sin sesión.
- 403: rol o CSRF.
- 404: recurso inexistente o ajeno.
- 409: conflicto.
- 429: límite, con Retry-After.
- 202: trabajo asíncrono aceptado e identificador consultable.

No utilizar GET para mutar.

## 10. Pantallas y experiencia

### Públicas

- Login.
- Registro según configuración.
- Verificación.
- Recuperación.
- Nueva contraseña.

### Privadas

- Onboarding.
- Panel principal.
- Sesión activa.
- Calendario.
- Historial y detalle.
- Rutinas.
- Catálogo.
- Gráficas.
- Recuperación.
- Objetivos.
- Informes y chat.
- Notificaciones.
- Ajustes de cuenta.
- Privacidad.
- Sesiones abiertas.

### ADMIN

- Usuarios.
- Detalle de gestión de cuenta.
- Registro público.
- Configuración de IA global.
- Consumos y presupuesto.
- Trabajos.
- Auditoría.

El panel nunca mostrará claves ni conversaciones ajenas.

### Requisitos de interfaz

- Diseño móvil prioritario.
- Controles cómodos entre series.
- Teclado numérico cuando corresponda.
- Última marca visible.
- Temporizador persistente.
- Confirmación para descartar pendientes.
- Estados vacíos útiles.
- Skeletons.
- Reintentos.
- Formularios validados.
- Navegación por teclado.
- Etiquetas accesibles.
- Contraste WCAG AA.
- Alternativas tabulares a gráficas.
- Tema claro, oscuro y preferencia del sistema.

### Notificaciones

Internas:

- Informe listo.
- Fallos recuperables.
- Avisos de cuenta.

Email:

- Verificación.
- Recuperación.
- Invitaciones.
- Avisos de seguridad.
- Resumen semanal opcional.

No incluir detalles fitness sensibles por defecto en email.

No exigir push del navegador.

## 11. Privacidad, retención y seguridad operativa

### Exportación

Exportación asíncrona de datos propios en:

- JSON versionado.
- CSV.

Incluir unidades, zona horaria y versiones de fórmulas.

Incluir historial, rutinas, métricas e informes.

Nunca incluir secretos o datos ajenos.

Proteger CSV contra fórmulas maliciosas.

Descarga autenticada con caducidad y nueva verificación de propietario.

Temporales fuera del directorio público y con limpieza automática.

### Eliminación

Solicitud con reautenticación.

Al solicitar:

- Revocar sesiones.
- Cancelar trabajos.
- Bloquear nuevas operaciones.
- Purgar datos activos en 24 horas mediante proceso reintentable.

El administrador podrá iniciar el mismo procedimiento desde gestión de cuentas.

### Retención inicial

- Auditoría mínima seudonimizada: 90 días.
- Logs operativos: 14 días.
- Exportaciones temporales: 24 horas.
- Backups: 30 días.

La auditoría no conservará contenido fitness.

Las reservas de gasto incierto requieren conciliación y no deben desaparecer por limpieza prematura.

### Backups y supresiones

Backups diarios cifrados fuera del servidor.

Explicar que borrar una cuenta no elimina instantáneamente backups antiguos ni datos enviados previamente a proveedores.

Mantener registro mínimo de supresiones para reaplicarlas tras restaurar.

Conservarlo hasta que expiren los backups afectados.

No devolver usuarios borrados a servicio antes de reaplicar supresiones.

Documentar las políticas reales de los proveedores elegidos, sin inventar garantías.

### Seguridad operativa

- CSP.
- HSTS bajo HTTPS.
- Protección de framing.
- No sniff.
- Política de referrer.
- Sanitización.
- CSRF.
- Permisos de archivos.
- Imágenes no root donde sea viable.
- Actuator no público salvo salud mínima.
- Logs estructurados con requestId.
- Rotación y redacción de cabeceras y secretos.

Comprobar administración de sesiones y concurrencia.

## 12. Configuración y despliegue

### Variables de entorno

Entregar `.env.example` comentado y sin secretos reales.

`.env` ignorado por Git y restringido al operador.

Variables mínimas:

```dotenv
APP_ENV=production
APP_PUBLIC_URL=https://fitness.example.com
APP_DOMAIN=fitness.example.com

POSTGRES_DB=fitness
POSTGRES_USER=fitness
POSTGRES_PASSWORD=CHANGE_ME

SMTP_HOST=
SMTP_PORT=587
SMTP_USERNAME=
SMTP_PASSWORD=
SMTP_FROM=
SMTP_STARTTLS=true

OPENAI_API_KEY=
DEEPSEEK_API_KEY=

BACKUP_DESTINATION=
BACKUP_ENCRYPTION_RECIPIENT=
```

Compose conectará backend y DB mediante nombres de servicio.

Las contraseñas nunca se incorporarán al bundle React o a las imágenes.

Proveedor, modelo, cuotas y presupuesto se configuran mediante ADMIN y se guardan en DB.

No guardar secretos en variables `VITE_*`.

URL pública y proxy de confianza explícitos.

No derivar enlaces de recuperación de cabeceras no confiables.

Producción rechazará secretos de ejemplo y configuraciones esenciales ausentes.

IA deshabilitada permitirá seguir usando la aplicación.

SMTP pendiente impedirá habilitar registro público y flujos que dependan del envío. Mostrar diagnóstico al operador.

### Compose

Desarrollo:

- Frontend.
- Backend.
- PostgreSQL.
- Mailpit.
- Configuración cómoda para desarrollo.

Producción:

- Caddy.
- Frontend.
- Backend.
- PostgreSQL.
- Volúmenes persistentes de DB y certificados.
- Healthchecks.
- Políticas de reinicio.
- Límites de recursos.
- Espera saludable de DB.
- Migraciones controladas.

TLS requiere DNS y puertos adecuados.

Documentar despliegue detrás de un proxy existente.

### README operativo

Explicar:

1. Requisitos de Docker.
2. Configuración inicial.
3. Arranque.
4. Creación del primer ADMIN.
5. Configuración de SMTP.
6. Configuración de IA.
7. Apertura del registro.
8. Smoke test.
9. Actualización.
10. Backup y restauración.

Como orientación inicial, proponer 2 vCPU y 4 GB RAM con disco suficiente, sujeto a medición.

Separar costes de infraestructura y llamadas IA.

### Backup y restauración

Entregar scripts con:

- pg_dump.
- Compresión.
- Cifrado.
- Verificación del resultado.
- Almacenamiento externo.

Restaurar en entorno aislado.

Comprobar:

- Esquema.
- Migraciones.
- Datos.
- Integridad funcional.
- Reaplicación de supresiones.

Objetivos operativos iniciales:

- RPO: 24 horas.
- RTO: 4 horas.

Son objetivos condicionados a respaldos operativos y ejercicio real documentado.

### Actualización

Antes de actualizar:

- Backup.
- Revisión de migraciones.
- Actualización.
- Smoke test.
- Procedimiento de recuperación.

El rollback de imagen no revierte automáticamente un esquema incompatible.

### CI

- Formato y lint.
- Typecheck.
- Unitarias.
- Integración PostgreSQL.
- Build frontend y backend.
- E2E.
- Construcción de imágenes.
- Revisión de dependencias.
- Detección de secretos.

No publicar ni desplegar automáticamente sin configuración expresa del propietario.

## 13. Plan de ejecución y puertas de aceptación

Todas las fases son necesarias para la entrega completa. Las casillas marcadas indican criterios cumplidos en el alcance actual. Una casilla abierta puede tener avances parciales, descritos al inicio de su fase.

### Fase 1 — Base y contratos

**Completa.** Ver [verificación](docs/verification.md), FoundationTest y scripts/verify-contracts.py. El contrato vigente es OpenAPI 0.9.0.

Implementar:

- [x] Estructura.
- [x] Versiones.
- [x] Compose de desarrollo.
- [x] Esquema inicial.
- [x] Convenciones.
- [x] Registro de decisiones técnicas.
- [x] OpenAPI inicial.
- [x] CI.

Aceptación:

- [x] Frontend y backend arrancan.
- [x] Migraciones sobre DB vacía.
- [x] Lint, typecheck y build pasan.
- [x] Salud básica verificable.

### Fase 2 — Identidad y administración

**Completa.** Ver IdentityTest, BootstrapCliIT e identity.spec.ts. El correo se probó con Mailpit. El SMTP del propietario queda para la puesta en servicio.

Implementar:

- [x] Registro y correo.
- [x] Sesiones.
- [x] Recuperación.
- [x] Bootstrap.
- [x] Roles.
- [x] Panel de cuentas.

Aceptación:

- [x] Recorrido completo con Mailpit.
- [x] Suspensión y reset revocan acceso.
- [x] Pruebas de aislamiento.
- [x] Protección concurrente del último ADMIN.

### Fase 3 — Catálogo, planificación y registro

**Completa.** Ver [entrenamiento](docs/training.md), Training.test.ts y training.spec.ts. Las sesiones conservan instantáneas de la plantilla.

Implementar:

- [x] Perfil.
- [x] Objetivos.
- [x] Catálogo.
- [x] Rutinas.
- [x] Calendario.
- [x] Sesiones mixtas.
- [x] Series.
- [x] Temporizador.

Aceptación:

- [x] Crear, editar, duplicar y completar fuerza.
- [x] Registrar spinning.
- [x] Registrar actividad personalizada.
- [x] Cambiar plantillas no altera sesiones previas.

### Fase 4 — Autoguardado y offline

**Completa.** Ver offline.spec.ts, training.spec.ts e identity.spec.ts. La cola de entrenamiento se conserva por cuenta y permite recuperar o exportar cambios.

Implementar:

- [x] IndexedDB.
- [x] Cola.
- [x] Revisión.
- [x] Idempotencia.
- [x] PWA.
- [x] Resolución de conflictos.

Aceptación:

- [x] Recuperación tras recargar, cerrar y reabrir.
- [x] Repetir mutaciones no duplica.
- [x] Conflicto visible entre dos pestañas.
- [x] Cuentas distintas no comparten caché ni pendientes.

### Fase 5 — Métricas y progreso

**Completa.** Ver [progreso](docs/progress.md), ProgressTest, Progress.test.tsx y progress.spec.ts. Cambiar el plan histórico conserva la puntuación hasta confirmar una nueva versión.

Implementar:

- [x] Agregados.
- [x] Récords.
- [x] Recuperación.
- [x] Puntuación versionada.
- [x] Gráficas.

Aceptación:

- [x] Fixtures calculables verifican fórmulas.
- [x] Conversiones de unidades correctas.
- [x] Huecos y descansos correctos.
- [x] Recalcular tras editar o eliminar.
- [x] Diferenciar seguimiento y rendimiento fisiológico.

### Fase 6 — IA global y control de gasto

**Completa en el alcance de aceptación con fixtures.** Ver [operación](docs/ai.md) y [evidencias](docs/verification.md). IA desactivada de inicio. Informes de sesión, día y semana bajo demanda, análisis opcional al completar y chat privado. La recuperación de trabajos automáticos corresponde a fase 7. Sin pruebas de pago ni claves reales.

Implementar:

- [x] Adaptadores reales.
- [x] Configuración ADMIN.
- [x] Ledger y reservas.
- [x] Informes.
- [x] Chat.

Aceptación:

- [x] Proveedor simulado verifica esquema y contexto.
- [x] Pruebas concurrentes bloquean sobreconsumo.
- [x] USER no modifica ajustes.
- [x] Claves ausentes de API, bundle y logs.
- [x] Probar ambos adaptadores mediante fixtures.

Prueba real con proveedor únicamente si existen claves autorizadas.

Documentar cuando no se haya realizado.

### Fase 7 — Jobs, correo y cierre diario

**Completa en el alcance de aceptación.** Ver [operación](docs/jobs.md) y [verificación](docs/verification.md). Las dos frecuencias de IA requieren elección explícita. El aviso semanal enlaza al progreso privado. Las pruebas de correo usan Mailpit y las de IA usan fixtures.

Implementar:

- [x] Persistencia.
- [x] Leases.
- [x] Barrido por zona horaria.
- [x] Resúmenes semanales.
- [x] Outbox.

Aceptación:

- [x] Reinicios recuperan pendientes.
- [x] DST no duplica cierres.
- [x] Cambio de zona no duplica trabajos.
- [x] Sesiones a medianoche conservan asignación coherente.
- [x] Datos tardíos invalidan informes anteriores.
- [x] Fallos externos no pierden trabajos.
- [x] NO_DATA no genera cero ni llamada innecesaria.

### Fase 8 — Privacidad y experiencia completa

**Completa en la rama de trabajo.** Ver [privacidad](docs/privacy.md) y [evidencias](docs/verification.md). La comprobación de accesibilidad cubre los recorridos ensayados. Quedan para la fase 9 la validación en destino y el simulacro integral de restauración.

Implementar:

- [x] Exportación.
- [x] Borrado.
- [x] Notificaciones.
- [x] Accesibilidad.
- [x] Estados completos.
- [x] Móvil.
- [x] Modo oscuro.

Aceptación:

- [x] Exportación solo de la cuenta propia.
- [x] Purga de datos y temporales.
- [x] Recorridos por teclado.
- [x] Recorridos en viewport móvil.
- [x] Sin páginas vacías o botones esenciales ficticios.

### Fase 9 — Producción y entrega

**Parcial.** Pasó el [simulacro local](docs/verification.md) con base vacía, reinicio del MIC, copia cifrada y restauración sin red. Las guías de [usuario](docs/user-guide.md), [ADMIN](docs/admin-guide.md) y [operación](docs/operations.md) incluyen los pasos de puesta en servicio. Sin despliegue ni publicación de imágenes de release.

Implementar:

- [x] Compose de producción.
- [x] HTTPS documentado.
- [ ] Endurecimiento. Controles de configuración probados, falta verificar el edge y la retención de logs en destino.
- [ ] Backup y restore. Scripts y simulacro local probados, falta almacenamiento independiente y programación real.
- [x] Guías.
- [x] Matriz final con las comprobaciones pendientes identificadas.

Aceptación:

- [ ] Despliegue limpio de prueba. Requiere autorización para desplegar y entorno de destino.
- [x] Reinicio conservando datos en laboratorio.
- [x] Restauración probada en PostgreSQL aislado.
- [x] Flujo E2E completo en laboratorio con proveedor HTTP y SMTP locales.

La entrega en destino sigue pendiente. Los objetivos de RPO de 24 h y RTO de 4 h no se han acreditado en producción.

### Fase 10 — Rediseño visual y experiencia de uso

**Planificada.** Mantener el minimalismo de Awesomic y dar prioridad a las tareas que se hacen entre series. Conservar el MIC, OpenAPI, la lógica de negocio, los datos y las rutas existentes. Completar la revisión visual antes del despliegue definitivo.

#### 10.1. Sistema de diseño

- [ ] Centralizar los valores en los tokens de la SPA y sincronizar las variables CSS y los temas. Usar Inter como única familia de marca, con respaldo del sistema.
- [ ] Aplicar la siguiente escala tipográfica en unidades relativas, respetando el zoom del navegador.

| Uso | Tamaño de referencia | Peso |
| --- | --- | --- |
| Métricas destacadas | 32 px | 700 |
| Título de página | 28 px | 700 |
| Sección | 20 px | 600 |
| Título de tarjeta | 16 px | 600 |
| Texto general | 14–16 px | 400 |
| Texto secundario | 13 px | 400 |

- [ ] Usar radios de 10 px para campos, 12 px para botones, 16 px para tarjetas y 20 px para diálogos. Unificar espaciados en 4, 8, 12, 16, 24 y 32 px.
- [ ] Mantener fondos neutros y reservar el verde esmeralda para acciones principales, navegación activa, progreso y objetivos cumplidos. Verificar el contraste de cada combinación antes de adoptarla.

| Función | Color de partida |
| --- | --- |
| Acento y estado al pasar el puntero | `#047857` y `#065F46` |
| Acento en tema oscuro | `#34D399` |
| Fondos claro y oscuro | `#F6F7F9` y `#101114` |
| Texto sobre fondo claro | `#18181B` |
| Error | `#DC2626` |

- [ ] Crear `Button` con variantes `primary`, `secondary`, `outline`, `ghost` y `danger`. Cubrir foco visible, pulsación, puntero, carga y deshabilitado. Preservar el tipo de botón y evitar envíos duplicados.
- [ ] Compartir `Card`, `StatCard`, `Input`, `Badge`, `Modal`, `Tabs`, `ProgressBar` y `Skeleton`. Unificar iconos con Lucide y proporcionar nombres accesibles a los controles.

#### 10.2. Pantallas y navegación

- [ ] Diseñar Inicio con resumen del día, actividad prevista, borradores y una acción destacada para empezar o continuar. Usar datos reales de la cuenta y distinguir descanso de ausencia de datos.
- [ ] En móvil, colocar Inicio, Entrenar, Progreso, IA y Perfil en la barra inferior. Mantener accesibles Ejercicios, Mi cuenta, Privacidad y avisos, Estado, apariencia, cierre de sesión y Administración según permisos.
- [ ] Compactar calendario, catálogo, rutinas e historial. En el editor, mantener visibles la última marca, el temporizador y el estado del autoguardado. Evitar que la barra o el teclado tapen los campos y las acciones.
- [ ] Mejorar la jerarquía de métricas, gráficas, unidades y leyendas en Progreso. Conservar las alternativas tabulares y aprovechar el ancho disponible en escritorio.
- [ ] Extender los componentes a acceso, registro, recuperación, perfil, cuenta, privacidad, informes, chat, estado y administración. Revisar carga, error, reintento, confirmaciones, estados vacíos y funcionamiento con IA desactivada.

#### 10.3. Criterios de aceptación

- [ ] Registrar con Playwright capturas comparables antes y después por pantalla, en móvil y escritorio, con tema claro y oscuro y datos de prueba. Verificar también la preferencia del sistema.
- [ ] A 390 px de ancho, poder iniciar o retomar un entrenamiento desde Inicio sin desplazarse. Comparar el número de pasos y el desplazamiento para registrar una serie con la versión anterior.
- [ ] Verificar teclado, foco en diálogos, etiquetas, contraste WCAG AA y controles táctiles de al menos 44 × 44 px. Comprobar que no hay desbordamiento horizontal de página ni información transmitida solo por color.
- [ ] Pasar `npm run check`, las pruebas de componentes y las regresiones Playwright de entrenamiento, recuperación offline, conflictos entre pestañas, privacidad y permisos. Repetir el recorrido de la sección 15 con proveedores simulados.
- [ ] Registrar resultados, capturas y limitaciones en la matriz y en `docs/verification.md`. Usar exclusivamente datos de prueba sin secretos.

## 14. Matriz mínima de pruebas

| Área | Evidencia obligatoria |
| --- | --- |
| Identidad | Registro, verificación, reset, tokens caducados y reutilizados, sesiones revocadas, CSRF y límites |
| Aislamiento | A no lee, modifica o exporta datos de B, incluidos IDs anidados, chat, catálogo y trabajos |
| Administración | Permisos USER, último ADMIN concurrente, suspensión y auditoría sin secretos |
| Offline | Pérdida de red, reload, respuesta perdida tras commit, reenvío idempotente, conflicto y cambio de cuenta |
| Métricas | Epley, volumen, conversiones, objetivos cero inválidos, descansos, NO_DATA y revisión histórica |
| IA | Credencial ausente, 401, 429, 5xx, respuesta inválida, timeout incierto, reintentos y presupuestos concurrentes |
| Jobs | Reinicio, lease vencido, dos workers, DST, cambio de zona y sesión tardía |
| Privacidad | Exportación ajena denegada, CSV seguro, borrado reintentable y supresiones tras restaurar |
| Diseño y experiencia | Capturas comparables, navegación móvil, foco, contraste y regresiones de la fase 10 |
| Producción | Migraciones, imágenes, salud, persistencia, backup/restore y configuración insegura rechazada |

Usar reloj controlable y proveedores HTTP simulados.

La CI no dependerá de llamadas reales a IA.

Escribir pruebas significativas sobre comportamiento; no replicar la implementación para obtener cobertura artificial.

Mantener evidencia de comandos y resultados.

Distinguir ejecución real de procedimiento documentado.

## 15. Definición de terminado

El proyecto estará terminado cuando:

- Todos los módulos y criterios obligatorios estén implementados e integrados.
- No existan TODO esenciales.
- No haya credenciales fijas.
- No haya mocks de producción.
- No haya pantallas simuladas.
- Las pruebas y builds correspondientes pasen.
- Las limitaciones externas estén explicadas con evidencia.
- Código y configuración estén libres de secretos.
- La API esté documentada.
- El seed productivo se limite al catálogo.
- Existan guías de usuario, ADMIN y operación.
- Existan `.env.example` y scripts de verificación, actualización y backup/restore.

### Demostración E2E requerida

**Ejecutada en laboratorio.** scripts/acceptance.sh combina CLI de bootstrap, navegador, Mailpit, proveedor HTTP local, control de calendario en PostgreSQL y restauración aislada. Ver [evidencias y alcance](docs/verification.md). La comprobación de cierre se realiza al reiniciar el MIC tras las acciones ADMIN.

1. Operador crea ADMIN.
2. ADMIN configura registro e IA.
3. Usuario se registra y verifica su correo.
4. Usuario registra fuerza y spinning con autoguardado.
5. Recupera un borrador offline.
6. Completa el entrenamiento.
7. Recibe un informe.
8. Consulta sus gráficas.
9. El cierre diario respeta descanso y NO_DATA.
10. ADMIN suspende y reactiva la cuenta.
11. ADMIN envía un reset sin acceder a datos fitness.
12. Se restaura un backup en un entorno aislado.

### Datos que aportará el propietario

- Dominio y DNS.
- SMTP.
- Secretos de base de datos.
- Claves de IA.
- Destino y configuración de backups.

Estar preparado para desplegar no equivale a haber desplegado en el servidor del propietario.
