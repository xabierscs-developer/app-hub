# Revisión previa de repositorios

Se inspeccionaron los ocho checkouts de /workspace antes de implementar. Todos
estaban limpios. No se encontraron AGENTS.md en estos repositorios ni en el
workspace (excluyendo dependencias de herramientas). No se modificaron los siete
repositorios de aplicaciones existentes.

| Repositorio | Fuentes revisadas y conclusiones |
|---|---|
| app-hub | README; docs/apps.md, cicd.md, ARQUITECTURA.md; Makefile; workflows validate/build/deploy; catálogo y Compose finance; edge/Caddyfile y sitio finance; platform-up.sh; backup.sh. Contratos y operación centralizados, solo tailnet, SOPS/age, backups PostgreSQL ya soportados por etiquetas. |
| exec-appadministration | README, Dockerfile, flujo CI y estructura internal. Catálogo estricto, único docker.sock, releases por repo/digest, variables de imagen por componente. No requiere cambios para una nueva app válida. |
| mic-appadministration | README, Dockerfile, CI, estructura de módulos/pruebas. Java 21, API de operaciones sin docker.sock, sesiones y autorización propias, SQLite. No reutilizar su identidad como autorización fitness. |
| spa-appadministration | README, Dockerfile, CI y package.json/estructura. React/TS/Vite, cliente desde contrato, history fallback, nginx no root, base develop. |
| libreria-punto-aparte | README, Dockerfile, CI, backend/pom y estructura. API pura, MySQL, contrato compartido y build multietapa; pruebas reales de persistencia. |
| spa-libreriapuntoaparte | README, Dockerfile y CI. Cliente generado, contrato fijado, proxy bajo mismo origen, cabeceras y healthz. |
| mic-finance | README, pom.xml, Dockerfile, CI y bases de pruebas/contrato. Boot real 4.2.0, diseño por capas, MySQL, contratos y concurrencia. Sus decisiones JDBC/manual sessions no sustituyen los requisitos JPA/Spring Session de fitness. |
| spa-finance | README, package.json, Dockerfile, CI, nginx.conf/plantilla y estructura. Contrato vendorizado verificado, proxy mismo origen, accesibilidad y temas, cookies distintas PRE/PRO. |

No se considera que leer documentación pruebe un despliegue. Hay afirmaciones
desactualizadas en documentación de la plataforma, por ejemplo el soporte del token
CI que mic-appadministration ya describe implementado y las versiones de Boot.
La integración nueva se valida por comandos y pruebas propios.

El conector de GitHub devuelve 404 para mic-gymtrackingai y spa-gymtrackingai del
propietario xabierscs-developer. No se presupone que existan remotamente ni que
puedan publicarse. Los nuevos proyectos se preparan localmente.
