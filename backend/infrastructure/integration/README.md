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

## Pruebas de Entrenamientos e IA de T11

La suite usa el Gateway, Autenticación, Entrenamientos e IA reales, junto con tres bases PostgreSQL desechables. Simula Ollama y las respuestas de Progreso y Gamificación. Comprueba planificación recurrente, pausa y reanudación, autorización por propietario, reintentos, cierre al 80 %, persistencia de las recomendaciones e historial del chat. También comprueba que los borradores válidos solo se guardan como misiones tras confirmarlos y que Entrenamientos sigue disponible si falla IA.

Desde la raíz del repositorio, con Java 21, Python 3.11 o superior y Docker Desktop activo:

```powershell
.\backend\mvnw.cmd -f backend/api-gateway/pom.xml -DskipTests package
.\backend\mvnw.cmd -f backend/services/auth-service/pom.xml -DskipTests package
.\backend\mvnw.cmd -f backend/services/training-service/pom.xml -DskipTests package
python -m pip install -r backend/infrastructure/integration/requirements-test.txt
python -B -m pytest -p no:cacheprovider backend/infrastructure/integration/test_training_ai.py
```

Las pruebas cierran los procesos, eliminan el contenedor de prueba y descartan los logs temporales. Usan puertos de loopback asignados para cada ejecución y bases propias.

Para agregar la comprobación de chat y borrador con Ollama, inicia Ollama en el puerto 11434 y comprueba que esté instalado el modelo `qwen3:4b-instruct-2507-q4_K_M`. Luego ejecuta:

```powershell
python -B -m pytest -p no:cacheprovider backend/infrastructure/integration/test_training_ai.py --real-ollama
```

Para validar el contrato de mensajería y la recuperación tras una caída del broker, usa las pruebas de Entrenamientos con RabbitMQ y PostgreSQL desechables.

```powershell
.\backend\services\training-service\scripts\verify-outbox.ps1
```

## Verificación aislada de T18

`verify_profile.py` verifica el contrato completo con los servicios reales Gateway, Autenticación, Entrenamientos e IA y un modelo HTTP simulado. Crea su propio PostgreSQL y tres bases nuevas, usa un secreto de perfil dedicado de prueba y no lee `.env.integration` ni toca sus volúmenes. Comprueba dos cuentas, edición del perfil, consentimiento selectivo, chat, recomendaciones, reinicio de IA, revocación del contexto y logout. Cierra los procesos y elimina su contenedor al terminar.

Usa los mismos requisitos de T11. Desde la raíz:

```text
python -B backend/infrastructure/integration/verify_profile.py
```

Para actualizar el entorno local existente, aplicar con la cuenta de migración el esquema del perfil de T03 y `V2__conversation_profile_revision.sql` de IA; configurar `TRAINING_PROFILE_CONTEXT_TOKEN` dedicado en el archivo privado del entorno y reconstruir las imágenes de Entrenamientos e IA. No utiliza ni altera el token de las reservas HP.
