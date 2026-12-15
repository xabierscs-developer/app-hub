# Qué reutilizar

| Decisión | Finance | Librería |
|---|---|---|
| Carpeta e id | finance en ambos | libreria-punto-aparte e id libreria |
| API | mic-finance compara rutas Spring con una copia de prueba mediante ContractTest | libreria-punto-aparte/backend genera interfaces Spring desde una revisión fijada en pom.xml y mapea modelos de dominio |
| SPA | spa-finance verifica api/openapi.yaml con specSha256 en api-contract.json | spa-libreriapuntoaparte descarga la especificación por SHA en scripts/generate-api.mjs |
| Cliente | typescript-fetch con hooks npm | typescript-fetch con hooks npm y caché por configuración |

Ambas registran dos imágenes por entorno, verifican app y spa y permiten pausa. Consulta sus app.yaml y compose.yaml antes de añadir servicios. El id gobierna el proyecto, las etiquetas y el deploymentId. El nombre de carpeta gobierna la ruta al contrato.

Para aplicaciones nuevas, el comando sync genera ambos consumidores juntos desde un commit local de App Hub. Combina el versionado de Librería con compilaciones sin descarga del contrato como en Finance. Versiona las fuentes resultantes en los dos repositorios. No ejecutes sync sobre Finance o Librería sin una migración explícita.
