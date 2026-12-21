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

## Verificación del despliegue completo de T12

Ejecutar desde una copia limpia de la rama que se va a demostrar. Se requiere PowerShell 7.4, Docker Desktop en modo Linux y Ollama en el equipo con el modelo `qwen3:4b-instruct-2507-q4_K_M`. El parámetro `-FlutterSmoke` también requiere Flutter en el PATH.

```powershell
.\backend\infrastructure\integration\verify-deployment.ps1 -FlutterSmoke
```

El script construye las imágenes y publica únicamente el Gateway en `127.0.0.1:18081`. Crea seis bases dentro de un PostgreSQL de prueba, ejecuta las migraciones del repositorio y verifica que cada rol solo pueda conectarse a su base. Aplica el mismo esquema de permisos que se usa para Neon. Cada ejecución genera sus propias credenciales y retira el proyecto de Docker, sus volúmenes y el archivo de configuración temporal al salir.

Si Maven dentro de Docker rechaza la CA de la red, compilar los cuatro JAR con Java 21 y el almacén de confianza de Windows. Usar `-LocalJava` para que Compose empaquete esos JAR. Si npm o pip también requieren la CA de la red, proporcionar el archivo PEM de confianza con `-TrustedCaFile`. Compose lo monta durante el build de los servicios que lo necesitan.

```powershell
.\backend\mvnw.cmd -f backend/api-gateway/pom.xml '-Djavax.net.ssl.trustStoreType=Windows-ROOT' '-Djavax.net.ssl.trustStore=NONE' -DskipTests package
.\backend\mvnw.cmd -f backend/services/auth-service/pom.xml '-Djavax.net.ssl.trustStoreType=Windows-ROOT' '-Djavax.net.ssl.trustStore=NONE' -DskipTests package
.\backend\mvnw.cmd -f backend/services/training-service/pom.xml '-Djavax.net.ssl.trustStoreType=Windows-ROOT' '-Djavax.net.ssl.trustStore=NONE' -DskipTests package
.\backend\mvnw.cmd -f backend/services/gamification-service/pom.xml '-Djavax.net.ssl.trustStoreType=Windows-ROOT' '-Djavax.net.ssl.trustStore=NONE' -DskipTests package
.\backend\infrastructure\integration\verify-deployment.ps1 -LocalJava -TrustedCaFile 'C:\ruta\ca.pem' -FlutterSmoke
```

### Demostración en Android

Conectar y autorizar el teléfono por USB. Ejecutar el mismo comando con `-Android`. Una vez terminados los chequeos, el script configura ADB y abre la aplicación con el Gateway del despliegue de prueba. Los contenedores se conservan durante la sesión de Flutter.

1. Crear una cuenta de prueba e iniciar sesión.
2. Planificar una misión para hoy. Registrar al menos el 80 % de sus ejercicios y completarla.
3. Comprobar el cambio de XP o nivel, la racha de un día y el aviso de misión en Progreso.
4. En Asistente IA, pedir un consejo breve de ejercicio y abrir la conversación desde el historial.

Para el informe, guardar una captura de `docker compose ps` que emite el script, otra de los resultados de recuperación y las capturas del teléfono que muestren racha, aviso y chat de la cuenta de prueba.

### Evidencia de la corrida del 20 de diciembre de 2026

Se usó una copia limpia de `microservicios` en `3f71826`. La compilación Java dentro de Docker encontró un error de confianza en Maven Central. Se empaquetaron con Compose los JAR compilados en Windows desde la misma copia, con los certificados del sistema. Para npm se usó la CA de confianza durante el build.

| Verificación | Resultado observado |
| --- | --- |
| Arranque con Compose | Seis servicios y Gateway saludables. RabbitMQ y PostgreSQL saludables. La inicialización de la topología terminó con código 0. |
| Separación de datos | Seis bases y seis roles. Las 36 combinaciones de permisos de conexión coincidieron con el aislamiento esperado. |
| Flujo por el Gateway | Registro, inicio de sesión, planificación, pausa y reanudación, cierre al 80 %, avance de nivel 1 a 2 y racha de un día. |
| Cliente Flutter | La prueba de humo pasó usando los repositorios reales de la aplicación. Verificó cuenta, misión, recompensa, racha, aviso e historial del chat a través del Gateway. |
| Reinicio y reentrega | El aviso llegó al reiniciar Notificaciones. Republicar el evento de cierre dejó una sola recompensa y un solo aviso. |
| Ollama | Chat, historial y sugerencia visibles. Con Ollama inaccesible, IA respondió 503. Entrenamientos siguió operativo y la salud de IA se recuperó al restaurar la conexión. |

La demostración física de Android queda pendiente de un dispositivo autorizado. Esta corrida verificó PostgreSQL local. La verificación final de la entrega requiere repetirla con el código integrado de #23 y #24 y comprobar el entorno de Neon que se vaya a usar en la demostración.

## T23: verificación automatizada aislada

[El verificador T23](t23/README.md) cubre los cuatro servicios de Edith con PostgreSQL/RabbitMQ desechables, JUnit, pytest y Node. Ejecutar desde la raíz `./backend/infrastructure/integration/t23/verify.ps1`. Es independiente del entorno manual de este documento y no utiliza .env.integration ni Ollama.
