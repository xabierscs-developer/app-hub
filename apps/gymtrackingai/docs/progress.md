# Progreso personal

Abre **Progreso** para consultar hasta 366 días por intervalo en la zona del perfil. Las tablas de las gráficas y la descarga JSON incluyen fechas sin valores. El cálculo usa los datos confirmados por el servidor. Sincroniza los cambios locales antes de consultar el informe. La API obtiene el propietario de la sesión, también para administradores.

## Rendimiento

Selecciona modalidad, ejercicio, variante y métrica. Los récords corresponden al intervalo seleccionado. En ritmo gana el menor valor. El resto de marcas comparan máximos. La tabla de detalle identifica las sesiones, revisiones y mediciones de origen.

- Solo cuentan series de trabajo. El volumen suma repeticiones por carga externa en kg. Epley estima la repetición máxima como carga × (1 + repeticiones / 30), con 1 a 10 repeticiones, carga positiva y sin asistencia ni peso corporal. Las variantes separan equipo, unilateralidad y asistencia.
- La fuerza relativa divide la estimación entre el último peso de la fecha o de los 30 días anteriores. Si falta, queda un hueco. Una libra equivale a 0,45359237 kg y una pulgada a 2,54 cm. Se conservan valor y unidad originales. La grasa corporal requiere método.
- El ritmo divide segundos entre km del mismo conjunto de actividades con distancia. Pulso medio, potencia, cadencia y esfuerzo se ponderan por duración disponible. Para comparar con el último día de cardio se requieren distancia positiva, desnivel y pulso en cada registro y la misma variante. Se busca la fecha anterior más próxima con diferencias de hasta 5 lpm, 5 m de subida por km y 20 % de distancia. Son criterios orientativos. No controlan terreno ni clima.
- Recuperación permite registrar horas de sueño, fatiga, sensaciones, molestias y anotaciones. Los datos son opcionales y carecen de interpretación clínica.

## Seguimiento v1

Se agrupan objetivos por ejercicio y unidad. Las repeticiones previstas se multiplican por el número de series cuando se indica. Cada objetivo aporta el mínimo entre 1 y realizado dividido entre objetivo. Se redondea la media multiplicada por 100. Las medidas personales no intervienen. Un día con actividad sin objetivos carece de nota.

Los descansos y la ausencia de datos dejan huecos. En Recuperación se puede confirmar una omisión, que vale cero solo si había objetivo y no hay actividad. La semana comienza el día configurado en el perfil. La media incluye solo días puntuables y se indica su cobertura sobre los días consultados.

La migración V8 conserva las versiones del plan. La planificación del mismo día o posterior se marca retrospectiva. Una modificación retrospectiva conserva la regla aplicada. Para aplicar el último plan, abre **Objetivos y revisiones por día** y confirma **Recalcular**. Se añade otra versión. Corregir o eliminar las fuentes actualiza la revisión e invalida resultados dependientes. Los agregados se calculan al consultar.

## Diseño

La SPA consume directamente los tokens de variables.css en src/design. El paquete conserva el catálogo JSON, la referencia visual y el equivalente para Tailwind. Cosmica usa la pila de sistema indicada cuando la fuente no está instalada. La imagen de montaña se sirve localmente y forma parte de la caché de la PWA.
