# Un contrato para dos repositorios

Edita solo `apps/<id>/openapi.yaml` en App Hub. Reserva `platform/openapi.yaml` para la administración. Mantén un documento autocontenido, con operationId únicos, tags estables, esquemas, errores y seguridad de cada operación. Conserva GET /api/<id>/v1/health o ajusta el healthcheck. Valida con `python -m openapi_spec_validator apps/agenda/openapi.yaml` (0.7.2). Confirma el archivo en Git antes de generar.

Con Java 21 y los dos proyectos locales, ejecuta desde App Hub lo siguiente. El script comprueba el SHA-256 del JAR antes de ejecutarlo.

```bash
jar=$(mktemp)
curl -fLsS https://repo.maven.apache.org/maven2/org/openapitools/openapi-generator-cli/7.28.0/openapi-generator-cli-7.28.0.jar -o "$jar"
python .agents/skills/alta-app/scripts/alta.py agenda sync \
  --api ../mic-agenda --spa ../spa-agenda --jar "$jar"
```

- En Spring Boot 3 incluye web y validation. Implementa `hub.contract.api.HealthApi` en un RestController y devuelve un Health con status UP. Prueba la ruta y los códigos HTTP con MockMvc. Las interfaces y modelos se generan en src/main/java/hub/contract.
- En la SPA importa HealthApi desde src/generated/app-hub y llama a getHealth con basePath vacío para usar el mismo origen. Comprueba los tipos y prueba la llamada a través del proxy.
- Tras cada cambio repite sync con el mismo JAR. Revisa y versiona en cada repo las fuentes generadas y app-hub-contract.json. Comprueba que ambas revisiones coinciden con el commit publicado. Si cambia el SHA al integrar la PR, regenera desde el commit integrado. El comando se ejecuta bajo demanda y detecta ediciones en las carpetas que gestiona. Resuelve cualquier diferencia antes de regenerar.

Para cambios incompatibles publica primero una versión compatible en la API, migra la SPA y retira después la versión antigua. No escribas DTO ni clientes HTTP paralelos.
