---
name: alta-app
description: Crear o actualizar una aplicación API Spring y SPA TypeScript con contrato OpenAPI en App Hub, catálogo de App Administration y despliegue PRE/PRO.
---

# Alta de aplicaciones

Trabaja desde la raíz de App Hub en una rama de develop actualizada. Consulta la [arquitectura de referencia](references/modelos.md) y trabaja con App Hub y los proyectos de destino. Confirma el id, repositorios, puertos libres por entorno, exposición y necesidades de persistencia en la petición y en el catálogo. Usa un id corto como `agenda`.

1. Ejecuta el alta una vez con los dos directorios de proyecto ya creados. Requiere Python 3.10+, PyYAML y jsonschema. El generador presupone repositorios `mic-<id>` y `spa-<id>` en xabierscs-developer. Para otros nombres usa --api-repo equipo/backend y --spa-repo equipo/web.

   ```bash
   alta=.agents/skills/alta-app/scripts/alta.py
   python "$alta" agenda init --name Agenda --pre 8201 --pro 8202
   python scripts/validate-catalog.py
   python scripts/validate-compose.py
   ```

2. Registra ambos repositorios oficiales por ID en .github/workflows/resolve-source.yaml según [la guía de alta](../../../docs/apps.md). Tras integrar el registro, ejecuta desde develop actualizada `python .agents/skills/alta-app/scripts/workflows.py agenda --api ../mic-agenda --spa ../spa-agenda`. El generador fija los reutilizables y scripts al SHA actual de App Hub.
3. Amplía el contrato inicial con las operaciones reales. Valídalo y confirma el cambio en Git. Sigue [generación y actualización](references/contratos.md) para conectar los dos proyectos.
4. Completa [despliegue y administración](references/despliegue.md). Comprueba catálogo, Compose, compilación y pruebas de los consumidores. Entrega las ramas coordinadas con el SHA de origen y señala los pasos de infraestructura pendientes. Despliega solo si está autorizado.

Para modificar un contrato existente, omite el alta. Usa el mecanismo de generación que ya tenga la aplicación. La plantilla cubre dos servicios sin BD. Para otro stack adapta los consumidores y conserva el catálogo como punto de integración.

## Ampliar el conocimiento

Guarda cada procedimiento independiente en `.agents/skills/<nombre>/SKILL.md` con nombre y descripción. En cada skill separa guías en `references/`, archivos parametrizados en `templates/` y automatización en `scripts/`. Enlaza las guías desde su procedimiento.
