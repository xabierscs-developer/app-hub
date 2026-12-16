
## Sesiones, revisiones y planificación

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
