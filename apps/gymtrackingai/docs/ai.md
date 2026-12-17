# IA, privacidad y costes

## Uso personal

En **Informes y chat**, revisa el proveedor antes de aceptar el aviso v2.
Puedes retirar el consentimiento guardando la casilla desmarcada. Si cambia
el proveedor, revisa tu elección antes de volver a enviar datos. La retirada
bloquea nuevas solicitudes. Una petición en curso puede terminar y facturarse.

La sesión se analiza al solicitarlo o después de completar si se activa esa
preferencia. El informe diario usa la fecha elegida y el semanal los siete días
que terminan en ella. Sin métricas no se genera informe. La revisión de progreso
es por cuenta. Cualquier cambio de revisión puede marcar un informe obsoleto
aunque afecte a otra fecha. Para actualizarlo solicita otra versión.

El chat envía la pregunta, agregados recientes y como máximo seis intercambios
de la conversación seleccionada con la misma revisión de preferencias. La página
muestra las 50 operaciones recientes. Al borrar un hilo desaparece su contenido
local en el servidor, con independencia de la contabilidad. No implica una
supresión retroactiva en el proveedor. Antes de activar el servicio consulta las
políticas vigentes de [OpenAI](https://platform.openai.com/docs/guides/your-data)
y [DeepSeek](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html).

El contexto excluye identificadores de cuenta, nombres de ejercicio, fuentes,
títulos y correo de perfil. El usuario puede añadir peso y altura, composición,
limitaciones actuales y notas. Las medidas se toman hasta la fecha final con
antigüedad máxima de 30 días. No escribas secretos ni datos identificativos en
texto libre. El filtro de direcciones de correo no garantiza anonimización.
La salida se muestra como texto. Las métricas se calculan en el MIC y el
informe debe superar JSON Schema y referirse a claves reales del contexto.

## Operación ADMIN

1. Monta las claves solo en el MIC mediante openai_api_key y deepseek_api_key en PRE y PRO. Se leen como OPENAI_API_KEY y DEEPSEEK_API_KEY. Deja vacío el archivo del proveedor sin configurar.
   Para rotar recrea el contenedor. Restringe el acceso al entorno, a Docker y
   a la salida de Compose. No incluyas valores en incidencias ni registros.
2. En **Administración → Configuración y consumo de IA** selecciona el modelo.
   Se admiten gpt-4.1-mini y deepseek-v4-flash con Chat Completions. Consulta
   las tarifas de [OpenAI](https://openai.com/api/pricing/) o
   [DeepSeek](https://api-docs.deepseek.com/quick_start/pricing) y comprueba la
   disponibilidad para tu cuenta. Introduce USD por millón de tokens de entrada
   sin caché, entrada en caché y salida. Cada guardado crea una versión.
3. Define funciones, cuotas, presupuesto, concurrencia, tokens y espera. Confirma
   con tu contraseña de cuenta. Para probar sin abrir funciones personales,
   habilita el servicio dejando informes y chat apagados. La prueba tiene coste.
   Desactivar el servicio conserva el historial y permite seguir entrenando.
4. Consulta el gasto por cuenta y los últimos 100 intentos, con prioridad para
   los inciertos. Las cuotas personales usan el día local y las globales el día
   UTC. El presupuesto usa el mes UTC. Configura alertas y límites adicionales
   en el proyecto del proveedor. El coste estimado puede diferir de la factura.

## Reservas y conciliación

El bloqueo de global_ai_settings serializa la admisión. Cada intento reserva
en usage_ledger la entrada estimada por bytes UTF-8 del cuerpo más 256 tokens
de margen, a precio sin caché, y la salida máxima. La transacción termina antes
de enviar. El coste se ajusta con usage, incluidos aciertos de caché. Los 5xx
transitorios conservan una estimación máxima. Se permiten tres intentos en total
con espera creciente y variación aleatoria para 429, 500, 502 y 503. Si
Retry-After supera diez segundos no se reenvía en la solicitud interactiva.
No hay reparación automática de informes inválidos.

Timeout, interrupción o consumo indeterminado dejan UNKNOWN sin reenvío
automático. El barrido convierte RUNNING de más de cinco minutos en UNKNOWN.
Contrasta hora, modelo y cuenta con los registros de facturación. En **Conciliar**
confirma el importe comprobado, incluyendo cero solo si consta ausencia de cargo.
Si no hay evidencia suficiente conserva la reserva. El reintento explícito de
ADMIN puede duplicar el gasto. Exige reautenticación y genera otra reserva
sin liberar la anterior. Para contenido personal se comprueban consentimiento,
revisión, tarifa y huella del contexto. ADMIN solo recibe metadatos.

El trabajo de análisis se guarda al completar la sesión. La llamada al
proveedor sucede después de confirmar el entrenamiento. Las frecuencias
diaria y semanal se autorizan por separado. Consulta [cierres y recuperación](jobs.md).
