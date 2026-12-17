# Entrenamientos y borradores

Entra en **Perfil** para elegir zona horaria e inicio de semana. El correo
semanal y el análisis automático son preferencias. No habilitan proveedores
ni conceden permiso para compartir datos físicos.

En **Ejercicios** puedes crear actividades privadas, cambiar el nombre, material
y grupo muscular y archivar el ejercicio. Solo ADMIN gestiona los globales.
Para ejercicios personalizados, añade los campos al preparar la plantilla o
al registrar el entrenamiento. Las opciones se separan por comas.

En **Entrenar** puedes empezar directamente o preparar una rutina. Ordena
los ejercicios, indica objetivos y descansos y guarda la planificación.
En el calendario semanal elige una plantilla, planifica sin plantilla o marca
descanso. Cada día tiene un plan activo. Reprogramar permite cambiar la fecha.
Elige un día libre para evitar conflictos. Iniciar una sesión copia el plan
y no altera la plantilla. Puedes registrar varias sesiones en el mismo día.

Las cargas externas y la asistencia se expresan en kg, las distancias en km
y las duraciones en segundos. La carga cero es válida. Las calorías son
estimaciones. Para anotar resistencia identifica la bicicleta y la escala.
Omite explícitamente los ejercicios que no hayas realizado. Completar requiere
al menos un ejercicio válido. El histórico conserva una copia de la sesión.
Duplica una sesión si quieres repetirla con otros valores.

## Cómo se guardan los cambios

- El editor guarda los cambios en IndexedDB, en una base por cuenta. No es
  almacenamiento cifrado. En equipos compartidos, cierra sesión al terminar.
  Si hay cambios pendientes, cancela el cierre para recuperarlos y guardarlos
  o exportarlos como JSON. Confirmar el cierre elimina los borradores locales.
- Las sesiones abiertas se envían tras aproximadamente un segundo sin cambios
  y al recuperar conectividad o cambiar a una pestaña oculta. Las plantillas
  y los planes requieren guardar explícitamente. Comprueba el estado mostrado.
- Abre primero la aplicación compilada con conexión y carga Entrenar. El
  service worker precarga únicamente la interfaz y recursos versionados.
  IndexedDB guarda los borradores editables de la última cuenta activa en
  este dispositivo. Sin red puedes reabrirlos y editarlos, sin autenticarte
  de nuevo ni consultar datos nuevos. Quien tenga acceso al navegador con
  la cuenta abierta puede ver esos borradores. No uses un equipo compartido
  para datos privados si no puedes cerrar la sesión.
- Al iniciar y recuperar la conexión se comprueba la cuenta antes de enviar.
  Si la sesión expiró, vuelve a entrar con la cuenta original. Las peticiones
  en curso conservan su identificador y contenido aunque se pierda la respuesta.
  Una modificación posterior se envía tras confirmar la revisión anterior.
- Al cerrar sesión puedes sincronizar, exportar los pendientes a un archivo
  privado o confirmar el descarte. Se limpian las copias editables y la cola
  de la cuenta y se notifica a las demás pestañas.
- Si dos pestañas guardan revisiones incompatibles, compara los valores y
  conserva el servidor o crea una copia independiente. Los planes copiados
  necesitan una fecha libre. Nunca se fusionan automáticamente.
- La prueba de arranque offline requiere el build PWA servido en localhost
  o HTTPS. Ejecuta las pruebas con un solo worker y la aplicación compilada.
  El servidor de desarrollo de Vite no instala este service worker.

## API y comprobaciones

GET /api/v1/training devuelve las instantáneas de la cuenta autenticada.
PUT en /api/v1/routines/{id}, /api/v1/plans/{id} y /api/v1/workouts/{id}
requiere CSRF, If-Match con revisión entre comillas y clientMutationId.
Para crear usa revisión cero. Repite el mismo cuerpo y UUID si se pierde
la respuesta. La API devuelve la revisión confirmada y ETag. Una mutación
reutilizada con otro contenido o una revisión obsoleta devuelve 409.
No reintentes una escritura obsoleta sustituyendo únicamente su revisión.

Para repetir la prueba usa el entorno local aislado descrito en
[Operación de identidad](identity-operations.md), con la misma variable de
contraseña, registro cerrado y una semana con huecos libres. Desde la SPA:

```bash
E2E_BASE_URL=http://localhost:13000 npm run test:e2e -- training --workers=1
```

La prueba modifica la cuenta local de prueba y requiere el catálogo de V4.
