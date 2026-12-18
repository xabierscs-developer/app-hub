# Privacidad y restauración

## Cuenta

En Privacidad y avisos, confirma la contraseña para preparar la copia. El
servidor requiere autenticación reciente, admite una copia en cola por cuenta
y limita las solicitudes a cuatro por hora. La lectura transaccional incluye
datos sincronizados, preferencias, objetivos, entrenamientos, métricas,
informes, conversaciones y consumo. Los borradores locales se guardan aparte
desde Entrenar. El JSON gymtrackingai/1 es la referencia para conservar tipos
y precisión. El CSV UTF-8 presenta ruta JSON Pointer, tipo y valor por fila.
Los valores que podrían iniciar fórmulas reciben un apóstrofo de protección.
Importa como texto. Las descargas guardadas quedan bajo tu control.

PostgreSQL guarda ambos archivos en export_jobs, fuera del servidor web. La
descarga exige sesión activa y titularidad incluso para ADMIN. Deja de estar
disponible a las 24 horas desde la solicitud. El proceso de limpieza se
ejecuta cada diez segundos mientras el MIC está activo. Excluir los datos de
export_jobs de las copias lógicas. La eliminación lógica de filas no garantiza
borrado físico inmediato de bloques o WAL.

La solicitud de borrado propia exige contraseña y confirmación. ADMIN puede
iniciarla con reautenticación desde gestión de cuentas. Se protege al último
administrador. Se cierran las sesiones, se bloquea el acceso y se cancelan
trabajos y exportaciones. La primera purga se programa a una hora. Ante un
fallo, la transacción revierte y se vuelve a intentar cinco minutos después.
Vigilar PURGE_RETRY, attempts y la antigüedad de deletion_requests. Escalar
antes de 24 horas si persiste el fallo. Las reservas inciertas siguen en el
libro de gasto con identificador aleatorio, sin contenido ni vínculo a la
cuenta. Conciliar según [IA y gasto](ai.md). Se limpia la auditoría a 90 días.

Borrar la cuenta no elimina archivos ya descargados, copias anteriores ni
solicitudes enviadas a terceros. OpenAI distingue entre registros de control
de abuso y estado de aplicación, con retención variable por producto y
controles contratados. DeepSeek describe conservación según fines y
obligaciones legales y almacenamiento en China. No se presupone retención
cero. Revisar las [condiciones de OpenAI](https://platform.openai.com/docs/guides/your-data)
y [DeepSeek](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html)
para la cuenta y jurisdicción antes de habilitar cada servicio.

## Restauración aislada

Usar psql con PGHOST, PGDATABASE, PGUSER y PGPASSFILE privado. El registro
mínimo de supresiones contiene UUID y fecha. Mantener una réplica independiente
y cifrada, actualizada con cada solicitud. El timer de [operación](operations.md) permite obtener un checkpoint cifrado cada
minuto. Ese intervalo deja una ventana de pérdida y requiere completar la réplica
por evento antes de certificar la recuperación de bajas. Una copia diaria por sí sola puede perder
solicitudes posteriores. El MIC conserva las entradas al menos 32 días
para cubrir los 30 días de backups. Si se amplía esa ventana o una purga
excede el plazo, prolongar también la retención independiente.

1. Congelar escrituras y obtener el registro vigente desde la fuente actual
   o su réplica con scripts/suppressions.sh snapshot /privado/bajas.csv.
   Verificar integridad, procedencia y cobertura hasta la última solicitud.
   Si falta evidencia, mantener cerrado el servicio.
2. Restaurar en una base aislada sin MIC, correo saliente ni acceso público.
   Aplicar las migraciones hasta V11. Apuntar las variables de psql a la
   base restaurada y confirmar el destino con psql -X -c 'select current_database()'.
3. Ejecutar scripts/suppressions.sh replay /privado/bajas.csv. En una
   transacción combina registros, invalida todas las sesiones y exportaciones
   y reaplica las bajas. Un fallo obliga a corregir y repetir sin abrir acceso.
4. Verificar que la consulta siguiente devuelve cero, revisar la existencia
   de ADMIN activo, bloquear reenvíos antiguos y conciliar trabajos y gasto
   con los registros posteriores a la copia antes de habilitar el MIC.

~~~sql
SELECT count(*) FROM users u JOIN suppressions s ON s.user_id=u.id;
~~~

Quedan para producción la automatización y vigilancia de réplica, backups
diarios cifrados fuera del servidor, rotación de logs operativos a 14 días
y simulacro completo con la infraestructura de destino.
