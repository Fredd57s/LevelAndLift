# Pruebas locales de integración

La rama local reúne los issues #1–#4 y #13–#15. El proyecto de Compose levelandlift-integracion publica el Gateway solo en 127.0.0.1:18080. La configuración privada está en .env.integration. El entorno usa cinco bases PostgreSQL nuevas con roles separados y un broker propio. Cada volumen pertenece a este proyecto de Compose.

Desde la raíz del repositorio, con Docker Desktop y Ollama activos:

```powershell
.\backend\infrastructure\integration\local.ps1 Status
.\backend\infrastructure\integration\local.ps1 Start
.\backend\infrastructure\integration\local.ps1 Stop
```

Start usa las imágenes ya compiladas y Stop conserva sus datos. El modelo es qwen3:4b-instruct-2507-q4_K_M. Con Android conectado y autorizado por USB, el script configura el puerto del Gateway y arranca Flutter.

```powershell
.\frontend\scripts\iniciar_android_usb.ps1 -BackendPort 18080
```

Registrar una cuenta de prueba en el entorno local. Las cuentas y los datos históricos de Neon quedan en su entorno. Para Flutter ejecutado en Windows, usar http://127.0.0.1:18080/api como API_BASE_URL.

Desde la raíz, `.\backend\infrastructure\integration\smoke.ps1` crea una cuenta y misiones locales para verificar registro, planificación, pausa, cierre, Progreso, recompensas, chat y cierre de sesión. Añadir `-SkipOllama` para probar solo los flujos de entrenamiento.

## Integración de los contratos

Entrenamientos autoriza el cierre mediante el contrato de Gamificación con X-Service-Token y el userId autenticado. Expone lecturas internas de proyección y de liquidación para reconciliar revisiones y recompensas. IA y Progreso intercambian métricas y sugerencias por usuario con ese mismo secreto interno. Las rutas internas quedan fuera del Gateway.

El publicador de Entrenamientos reemplaza el relay temporal del entorno de integración. El worker histórico de incumplimientos queda desactivado porque Entrenamientos aún carece de una lectura que confirme el cierre irreversible del día.

## Actualizar un entorno de prueba anterior al #5

Con PostgreSQL de integración en ejecución, detener y retirar el contenedor anterior de training-outbox-local si existe. Desde la raíz, aplicar V2 a la base de prueba y reconstruir Entrenamientos y la herramienta de topología. Si se usa TRAINING_ARTIFACT_SOURCE=local, compilar primero el JAR con Maven.

```powershell
$localCompose = @('--env-file','.env.integration','-p','levelandlift-integracion',
  '-f','compose.yaml','-f','backend/infrastructure/integration/compose.yaml','--profile','training')
Get-Content backend/services/training-service/src/main/resources/db/migration/V2__training_outbox_retry.sql -Raw |
  docker compose @localCompose exec -T postgres-test psql -X -1 -U postgres -d level_training -v ON_ERROR_STOP=1
docker compose @localCompose build training-service event-topology
.\backend\infrastructure\integration\local.ps1 Start
```

El publicador usa el mismo broker y conserva las filas de la outbox. Las variables antiguas TRAINING_RELAY_DATABASE_URL y TRAINING_RELAY_PASSWORD ya no se usan.

Si la imagen de event-topology falla por el certificado de npm, aplicar el [procedimiento con la CA de confianza](../rabbitmq/README.md#docker-y-coordinación-t02t05) y usar el nombre de imagen `levelandlift-integracion-event-topology`.
