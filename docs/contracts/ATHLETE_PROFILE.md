# T18 · Perfil deportivo (T03 / T04 / T13 / T22)

## Propiedad y alcance

Según `DATABASES.md`, Entrenamientos (T03) es dueño del perfil y lo persiste en `level_training`. No pertenece a Autenticación ni a Gamificación. La identidad es el UUID original de T13: no se crea otro usuario ni se modifican hashes, sesiones o URLs de Flutter.

La rama 18 incorpora `origin/microservicios` (f76927b) y usa los servicios completos T03 y T04 de esa integración. El perfil se importa desde el módulo canónico `backend/features/athlete-profile`; comparte el DataSource, las transacciones y la identidad validada de Entrenamientos. Se eliminó el arranque provisional de T03. El backend anterior conserva su adaptador de compatibilidad, compilado desde las mismas fuentes mediante Maven build-helper. No desplegar ambos como dueños simultáneos. Si se cambia de la base del monolito a `level_training`, exportar/importar la tabla conservando `owner_id` y `version`.

## API pública (Gateway → Entrenamientos)

- `GET /api/athlete/profile`: perfil del dueño de la sesión. Sin datos previos devuelve versión 0 y campos vacíos sin insertar una fila.
- `PUT /api/athlete/profile`: reemplaza las preferencias del dueño; todos los campos deportivos son opcionales. Requiere `version`, la de la última lectura. El servidor incrementa la versión en una transacción con bloqueo de fila. Un conflicto devuelve 409 y no aplica cambios.
- Solo `Authorization: Bearer <sesión T13>`. Se revalida contra `/internal/auth/validate`, sin caché. Sesión ausente, vencida o revocada: 401. T13 no disponible o respuesta inválida: 503.
- `ownerId`, `userId`, parámetros de dueño y `X-User-Id` no conceden acceso. Los campos desconocidos del cuerpo se rechazan. No existe una API pública para leer perfiles de terceros.
- Ambas respuestas usan `Cache-Control: no-store`.

Ejemplo de actualización:

```json
{
  "version": 0,
  "goal": "STRENGTH",
  "experience": "BEGINNER",
  "availableDays": [1, 3, 5],
  "minutesPerSession": 45,
  "equipment": ["DUMBBELLS", "BENCH"],
  "sharedFields": ["goal", "equipment"]
}
```

Respuesta: los campos anteriores, `ownerId`, `version: 1` y `updatedAt` UTC del servidor. Un campo omitido se vacía; PUT no es una actualización parcial. `version` debe ser un entero no negativo, sin coerción de textos o decimales.

| Campo | Valores |
|---|---|
| goal | null, GENERAL_FITNESS, STRENGTH, MUSCLE_GAIN, ENDURANCE, MOBILITY |
| experience | null, BEGINNER, INTERMEDIATE, ADVANCED |
| availableDays | [] o días ISO únicos 1=lunes…7=domingo; el servidor ordena la lista |
| minutesPerSession | null o entero de 10 a 180 |
| equipment | subconjunto sin duplicados de BODYWEIGHT, DUMBBELLS, BARBELL, RESISTANCE_BANDS, MACHINES, KETTLEBELL, BENCH, PULL_UP_BAR |
| trainingAdaptations | subconjunto sin duplicados de LOW_IMPACT, SEATED, LIMITED_RANGE, NO_ADDED_LOAD, MORE_REST, OTHER_ADAPTATION |
| trainingAdaptationNotes | texto opcional de hasta 1000 caracteres. Vacío o espacios equivale a null |
| sharedFields | subconjunto sin duplicados de goal, experience, availability, equipment, trainingAdaptations, trainingAdaptationNotes. Solo grupos con datos |

La disponibilidad representa preferencias semanales, **no crea sesiones ni cambia su calendario o zona horaria**.

## Consentimiento y contrato para T04

Todo permiso está desactivado por defecto. Guardar datos no implica compartirlos. La autorización se guarda en la misma transacción que los valores y puede retirarse en cualquier edición. El formulario permite elegir cada grupo por separado y elimina su permiso al vaciarlo.

`GET /internal/training/profile-context/{userId}` requiere `X-Service-Token` configurado en `TRAINING_PROFILE_CONTEXT_TOKEN`. Mantenerlo dentro de la red de servicios; el Gateway no publica rutas `/internal/**`. No es un endpoint para Flutter. Un secreto vacío o incorrecto devuelve 401.

Para el ejemplo anterior devuelve exactamente:

```json
{"context":{"goal":"STRENGTH","equipment":["DUMBBELLS","BENCH"]},"revision":1}
```

Sin consentimiento devuelve `context: {}` con la revisión actual. Un perfil aún no creado devuelve `{"context":{},"revision":0}`. `context` nunca incluye nombre, identidad, versión, metadatos ni campos no autorizados. `revision` va fuera del contexto y no se entrega al modelo. El grupo `availability` permite solo los días y minutos presentes. Usa `no-store`.

T04 obtiene el UUID de T13 y consulta este endpoint para cada chat, recomendación o borrador de rutina. Su adaptador vuelve a validar tipos y valores y elimina campos fuera de la lista permitida. Si falta el secreto, el servicio está caído o el formato no es válido, devuelve 503 antes de llamar al modelo. Nunca acepta el perfil desde Flutter.

El permiso de `trainingAdaptationNotes` es independiente de las opciones de adaptación. El texto autorizado se envía como datos en el mensaje de usuario del modelo. El chat guarda la pregunta original sin adjuntar el texto del perfil. Retirar el permiso afecta las consultas siguientes.

Cada conversación persistida tiene `profile_revision`. Si el perfil o su consentimiento cambian, T04 descarta el historial anterior para generar la siguiente respuesta y comienza con la pregunta actual. El identificador de la conversación y su dueño se conservan. Las conversaciones sin ID empiezan con la última pregunta; no importan historial de asistentes desde el cliente. Esto evita reintroducir datos antiguos desde otro dispositivo o tras un reinicio. Los mensajes anteriores siguen siendo información ya enviada: no se puede retirarla de un modelo que ya la recibió.

Las recomendaciones añaden solo el perfil autorizado al contexto de sesiones/Progreso. Su fingerprint incluye esos valores, por lo que quitar un permiso no reutiliza una sugerencia generada con el contexto anterior. Las sugerencias históricas siguen siendo consultables por su dueño; el perfil no se publica en eventos.

El chat del backend anterior conserva `ProfileService` → `OllamaChatAdapter`. La prueba `ProfileAiConsentTest` captura el cuerpo HTTP y verifica selección, aislamiento y revocación. El microservicio T04 utiliza su puerto `SportsContext` y se verifica con PostgreSQL y con el flujo integrado del Gateway.

Flutter no añade datos de perfil al cuerpo del chat. Al guardar preferencias reinicia el historial local del chat y descarta respuestas pendientes de la conversación anterior. También descarta cargas de perfil tardías al cambiar de cuenta. Esta limpieza aplica a este dispositivo; no borra información que la persona ya haya escrito manualmente en otro chat o enviado desde otro dispositivo.

## Persistencia y despliegue

`V1__athlete_sports_profile.sql` está en `classpath:db/profile`, con historial independiente `profile_schema_history`. Esto evita colisiones con las migraciones de Entrenamientos. No agregar esta ubicación al flujo principal de Flyway: `ProfileModule` ejecuta su migrador dedicado cuando está habilitado. No se publica un evento de registro ni se inicializa un jugador desde este módulo.

- T03: `TRAINING_DB_URL`, `TRAINING_DB_USER`, `TRAINING_DB_PASSWORD`, `AUTH_URL`, `TRAINING_INTERNAL_TOKEN` para reservas/lecturas de T03, y `TRAINING_PROFILE_CONTEXT_TOKEN` para IA. Puerto por defecto 8082.
- Producción: usar un usuario de migraciones para ejecutar una vez `--profile.migrate-on-start=true --profile.exit-after-migrate=true --spring.main.web-application-type=none`; después ejecutar con un usuario limitado a lectura/escritura y `TRAINING_PROFILE_RUN_MIGRATIONS=false`.
- El backend transitorio migra al arrancar si Flyway está habilitado. Se puede controlar por `--profile.migrate-on-start=true|false`.
- Docker: contexto `backend/`, Dockerfile `services/training-service/Dockerfile`. Su archivo `.dockerignore` específico limita el contexto a las fuentes del perfil y servicio; no incorpora configuración privada del monolito.
- Compose conserva el modo de Gateway existente e incluye los servicios completos T03/T04. Configurar un `TRAINING_PROFILE_CONTEXT_TOKEN` dedicado; ambos servicios reciben la misma credencial de perfil. No reemplaza el secreto de las reservas de HP.
- IA requiere aplicar `migrations/V2__conversation_profile_revision.sql` una vez con la cuenta de migraciones; en una base nueva aplicar V1 y V2. El servicio no ejecuta DDL con el usuario de aplicación.
- T22: entrada `Atleta → Mi perfil deportivo`, ruta Flutter `/athlete/profile` protegida por sesión. Reutiliza `TrainingApi` y `API_BASE_URL` existentes.

## Verificación

Desde la raíz (Java 21, Maven, Flutter):

```text
mvn -f backend/services/training-service/pom.xml test
mvn -f backend/pom.xml test
mvn -f backend/api-gateway/pom.xml test
cd frontend
flutter analyze
flutter test
```

`ProfileApiTest` utiliza H2 por defecto y admite PostgreSQL real mediante `PROFILE_TEST_DB_URL`, `PROFILE_TEST_DB_USER`, `PROFILE_TEST_DB_PASSWORD`. **Debe ser una base desechable**, porque limpia las filas del perfil antes de cada caso. Cubre lectura, persistencia tras reinicio, migración repetida, campos opcionales, validaciones, dos cuentas, sesión revocada, conflictos, endpoint interno y revocación.

Build de Docker normal: `docker build -f backend/services/training-service/Dockerfile -t level-training backend`. Alternativa si el entorno requiere compilar con el almacén de certificados del host: primero `mvn -f backend/services/training-service/pom.xml package`, después añadir `--build-arg ARTIFACT_SOURCE=local` a Docker. Ninguna alternativa desactiva TLS.


Prueba reproducible de la imagen con PostgreSQL desechable y validador T13 simulado:

```text
python backend/services/training-service/scripts/verify_image.py --image level-profile18-training:test
```

Crear previamente esa imagen con el Dockerfile. El script verifica el flujo HTTP dentro de Docker, la migración y su repetición, aislamiento, control de versión, consentimiento y persistencia tras reinicio. Elimina sus contenedores y red incluso al fallar. Solo utiliza credenciales de prueba generadas para ese entorno; no lee `.env`.


Verificación entre los servicios completos T03/T04/T13 y el Gateway:

```text
python backend/infrastructure/integration/verify_profile.py
```

Usar un Python con las dependencias de IA y Java 21. Requiere los jars empaquetados; crea bases nuevas, simula solo el modelo y limpia sus procesos y contenedor. Ver [resultados de la rama unificada](../verification/ISSUE18.md).
