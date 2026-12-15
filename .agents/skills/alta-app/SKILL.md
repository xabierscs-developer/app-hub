---
name: alta-app
description: Crear o actualizar una aplicación API Spring y SPA TypeScript con contrato OpenAPI en App Hub, catálogo de App Administration y despliegue PRE/PRO.
---

# Alta de aplicaciones

Trabaja desde la raíz de App Hub en una rama de develop actualizada. Lee [las diferencias entre Finance y Librería](references/modelos.md) antes de elegir el patrón. Confirma el id, repositorios, puertos libres por entorno, exposición y necesidades de persistencia en la petición y en el catálogo. Usa un id corto como `agenda`.

1. Ejecuta el alta una vez. Requiere Python 3.10+, PyYAML y jsonschema. El generador presupone repositorios `mic-<id>` y `spa-<id>` en xabierscs-developer. Ajusta el catálogo si difieren.

   ```bash
   alta=.agents/skills/alta-app/scripts/alta.py
   python "$alta" agenda init --name Agenda --pre 8201 --pro 8202
   python scripts/validate-catalog.py
   ```

2. Amplía el contrato inicial con las operaciones reales. Valídalo y confirma el cambio en Git. Sigue [generación y actualización](references/contratos.md) para conectar los dos proyectos.
3. Completa [despliegue y administración](references/despliegue.md). Comprueba catálogo, Compose, compilación y pruebas de los consumidores. Entrega las ramas coordinadas con el SHA de origen y señala los pasos de infraestructura pendientes. Despliega solo si está autorizado.

Para modificar un contrato existente, omite el alta. Usa el mecanismo de generación que ya tenga la aplicación. La plantilla cubre dos servicios sin BD. Para otro stack adapta los consumidores y conserva el catálogo como punto de integración.

## Ampliar el conocimiento

Guarda cada procedimiento independiente en `.agents/skills/<nombre>/SKILL.md` con nombre y descripción. En cada skill separa guías en `references/`, archivos parametrizados en `templates/` y automatización en `scripts/`. Enlaza las guías desde su procedimiento.
