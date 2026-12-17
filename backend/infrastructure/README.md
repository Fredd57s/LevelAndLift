# Infraestructura local de Level & Lift

Desde la raíz del repositorio, con Docker Desktop en modo Linux, usar el Compose raíz. El archivo de backend corresponde al PostgreSQL antiguo. El arranque básico inicia el Gateway y RabbitMQ. El monolito sigue en Windows hasta completar la migración.

## Primer arranque

En PowerShell, generar una clave privada una sola vez. Conservar el archivo local. RabbitMQ inicializa su usuario y vhost al crear el volumen. Para rotar la clave de un volumen existente, cambiarla también en el broker.

```powershell
if (!(Test-Path .env)) {
  $config = (Get-Content .env.example -Raw) -replace 'RABBITMQ_PASSWORD=', ('RABBITMQ_PASSWORD=' + [guid]::NewGuid().ToString('N'))
  [IO.File]::WriteAllText((Join-Path $PWD '.env'), $config)
}
docker compose config --quiet
docker compose up -d --build --wait
docker compose ps
curl.exe -fsS http://127.0.0.1:8080/health
docker compose exec rabbitmq rabbitmqctl list_vhosts
```

Se esperan dos contenedores healthy, estado UP y el vhost levelandlift. El Gateway publica solo en localhost. RabbitMQ comparte una red privada con los servicios. El volumen broker-data conserva los mensajes persistentes de colas durables. El exchange y las colas corresponden al [issue 5](../../docs/contracts/EVENTS.md). Para detener el conjunto conservando los datos, ejecutar `docker compose down`.

Si Maven dentro de Docker falla por certificados, usar Java 21 en Windows y poner `ARTIFACT_SOURCE=local` en .env. Recompilar tras cada cambio del Gateway antes de levantar Compose.

```powershell
.\backend\mvnw.cmd -f backend/api-gateway/pom.xml '-Djavax.net.ssl.trustStoreType=Windows-ROOT' '-Djavax.net.ssl.trustStore=NONE' -ntp package
docker compose up -d --build --wait
```

## Android y Ollama

Iniciar el monolito desde IntelliJ con SERVER_PORT=8090 y su configuración de Neon. Mantener ROUTING_MODE=legacy. La salud del Gateway solo comprueba el propio Gateway. Con el teléfono conectado por USB, verificar también el inicio de sesión desde Flutter.

```powershell
adb reverse tcp:8080 tcp:8080
Set-Location frontend
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080/api
```

Abrir Ollama en Windows. Si hace falta, descargar el modelo con `ollama pull qwen3:4b-instruct-2507-q4_K_M`. Ejecutar `ollama run qwen3:4b-instruct-2507-q4_K_M` y probar una consulta. El futuro contenedor ai-service recibe OLLAMA_BASE_URL con host.docker.internal y puerto 11434. Comprobar desde ese contenedor con `curl -fsS http://host.docker.internal:11434/api/tags`. Si solo responde desde Windows, revisar la interfaz de escucha y limitar el acceso a Docker Desktop en el firewall.

## Bases independientes en Neon

Primero confirmar la capacidad y el aislamiento según [DATABASES.md](../../docs/contracts/DATABASES.md). Usar un proyecto nuevo y vacío, separado del monolito. Desde backend/infrastructure/neon abrir psql con el propietario de migraciones, el host directo de Neon sin pooler y TLS. Ejecutar una vez, sin envolver en una transacción.

```text
psql -X "host=HOST_DIRECTO dbname=neondb user=PROPIETARIO sslmode=require"
\i create.psql
```

El script crea seis bases y roles sin inicio de sesión. La consulta de permisos debe devolver cero filas. Si falla, revisar los objetos creados antes de continuar. Las migraciones deben ejecutarse con ese mismo propietario en public. Para cada base, usar su nombre seguido de _app y asignar una contraseña distinta mediante el prompt de psql. Ejemplo para Entrenamientos.

```text
\password level_training_app
ALTER ROLE level_training_app LOGIN;
```

Repetir para level_auth, level_gamification, level_progress, level_ai y level_notifications. Verificar una conexión a la base propia y que otra de las seis rechace el acceso con ese rol. Mantener las credenciales del propietario fuera de Compose.

En .env, Java usa por ejemplo `TRAINING_DB_URL=jdbc:postgresql://HOST/level_training?sslmode=require`, TRAINING_DB_USER y TRAINING_DB_PASSWORD. Python y Node usan URI con contraseña codificada, por ejemplo `AI_DATABASE_URL=postgresql://level_ai_app:CLAVE@HOST/level_ai?sslmode=require`. Completar las variables correspondientes de cada perfil antes de activarlo. Nunca publicar .env ni la salida completa de docker compose config.

## Incorporación gradual

Cada perfil requiere el Dockerfile de su servicio en backend/services, curl y GET /health en el puerto de la [arquitectura](../../docs/contracts/ARCHITECTURE.md). La salud debe devolver 503 si faltan credenciales o conexión a su base. Validar el conjunto con `docker compose --profile services config --quiet`. Cuando esté disponible cada imagen, usar por ejemplo `docker compose --profile training up -d --build --wait`. Los perfiles individuales son auth, training, gamification, progress, ai y notification.

Activar ROUTING_MODE=services y ejecutar `docker compose --profile services up -d --build --wait` solo después de verificar las seis imágenes, sesiones, datos y consumidores. Para detener todos los perfiles usar `docker compose --profile services down`.

## Consumidores y operación de eventos (#17)

Ver [rabbitmq/README.md](rabbitmq/README.md) para la topología común, bootstrap no destructivo, inspección de fallidos y replay auditado por consumidor. El perfil opcional `events` utiliza la red privada y un volumen para auditoría.
