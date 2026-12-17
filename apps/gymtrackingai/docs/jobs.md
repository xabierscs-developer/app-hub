# Cierre y trabajos automáticos

## Preferencias

En **Informes y chat**, el aviso v2 separa el análisis de sesión al completar,
el informe diario y el semanal. Cada envío consume cuota. Las dos opciones
nuevas nacen desmarcadas, también para quienes ya aceptaron el aviso v1.
Cada una requiere consentimiento para el proveedor actual, activación por
ADMIN y presupuesto disponible. Desactivar la IA conserva los cierres locales.

El correo semanal se elige aparte en **Perfil**. Con SMTP y cifrado configurados
se encola un aviso con la fecha final de la semana y un enlace al progreso
privado. Las cifras se consultan tras iniciar sesión. No requiere IA.
Se omite si no hubo actividad o quedan borradores conocidos. Al retirar
la preferencia se cancelan los envíos pendientes antes de reclamarlos.

## Calendario

El primer barrido inicializa el cursor de cada cuenta activa en la víspera
local. Se cierra a partir de cinco minutos después del comienzo del día
siguiente en la zona IANA. El cursor avanza por fechas de calendario aunque
el día dure 23 o 25 horas. Cambiar de zona recalcula el instante pendiente
sin retroceder la fecha. La semana acaba el día anterior al inicio de semana
del perfil.

Cada minuto se incorporan hasta 100 altas o cambios de zona y se procesan
hasta 20 fechas vencidas y otras 20 con cambios. Cada cierre guarda estado,
puntuación, revisión y zona en PostgreSQL. Las gráficas usan el mismo cálculo
del MIC. NO_DATA conserva la puntuación nula. El cierre no modifica la sesión
activa. El usuario puede registrar y sincronizar más tarde.

Una sesión en curso o un borrador conocido marcan el cierre provisional.
Los borradores sin sincronizar se detectan al llegar al servidor. Las
correcciones invalidan el periodo afectado y se recalcula el cierre.
El historial conserva el informe anterior como obsoleto. Si ya hubo un
informe automático definitivo, la corrección por sí sola no vuelve a cobrarlo.
Para regenerarlo se puede solicitar otra versión manualmente.

## Recuperación y administración

Los trabajos de sesión se insertan antes de confirmar la transacción de
entrenamiento. Los de día y semana se insertan junto con el cierre. La
clave de generación agrupa cuenta, fecha local, tipo, sesión si procede,
revisión y versión de reglas. Un trabajador reclama una fila mediante
FOR UPDATE SKIP LOCKED. Renueva su concesión de 150 segundos cada 20 segundos.
Un propietario vencido no puede renovar la concesión del sustituto.

Cada intento vuelve a comprobar cuenta, preferencias, ajustes, vigencia,
cuota y presupuesto. Los cambios de configuración o preferencias omiten
trabajos antiguos. Los fallos transitorios reprograman hasta tres intentos,
con espera creciente, variación aleatoria y Retry-After. Si ya consta una
reserva en vuelo al vencer la concesión, el trabajo pasa a UNKNOWN y no se
reenvía. El barrido de IA conserva la reserva para su [conciliación](ai.md).

En **Administración → Trabajos y correo** se consultan estados, intentos,
fecha programada y errores sanitizados. Solo se ofrecen reintentos de FAILED,
con confirmación y reautenticación. Un reintento puede producir gasto o un
correo duplicado. La entrega externa exactamente una vez no está garantizada.
La bandeja SMTP usa cifrado, caducidad, bloqueo temporal y hasta tres intentos.
Un aviso semanal caduca a los siete días y solo se encola una vez por cuenta
y fecha de cierre semanal.
