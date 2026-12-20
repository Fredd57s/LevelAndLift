# Entrenamientos, issue 3

Servicio Java 21, puerto interno 8082. Respeta [las rutas de Flutter](../../../docs/contracts/API_CONTRACTS.md) y mantiene el Gateway en legacy durante la extracción. El núcleo usa puertos de planificación, misiones, persistencia, reservas y eventos. El adaptador de transacciones serializa las escrituras por atleta con una fila propia en training_locks. Las pausas seleccionan solo identificadores y revisiones del intervalo y modifican las sesiones en bloque.

## Pruebas desde la raíz

```powershell
.\backend\mvnw.cmd -f backend/services/training-service/pom.xml -ntp package
$env:TRAINING_ARTIFACT_SOURCE='local'
docker compose --profile training build training-service
```

Las pruebas usan H2 en memoria con Flyway y dobles HTTP locales de Autenticación y Gamificación. No necesitan Neon. El tiempo que imprime PAUSE incluye la petición HTTP y la validación simulada.

Para comprobar rollback, caída del broker, confirmación, enrutamiento y reenvío con PostgreSQL y RabbitMQ reales en contenedores desechables, ejecutar desde la raíz:

```powershell
.\backend\services\training-service\scripts\verify-outbox.ps1
```

## Base de datos y arranque

Preparar level_training según la [guía de infraestructura](../../infrastructure/README.md). Con el propietario de migraciones y el endpoint directo de Neon, ejecutar Flyway CLI desde esta carpeta con FLYWAY_URL, FLYWAY_USER y FLYWAY_PASSWORD definidos solo en la sesión de migración.

```powershell
flyway -locations=filesystem:src/main/resources/db/migration migrate
```

La aplicación deja Flyway desactivado en ejecución normal para evitar permisos de creación. Usar en el .env raíz TRAINING_DB_URL con JDBC y TLS, TRAINING_DB_USER=level_training_app y TRAINING_DB_PASSWORD. Reiniciar el perfil con `docker compose --profile training up -d --build --wait`. El servicio queda sin puerto público. Comprobarlo con `docker compose exec training-service curl -fsS http://localhost:8082/health`. Para construir desde fuentes omitir TRAINING_ARTIFACT_SOURCE. Para usar el JAR local, recompilar tras los cambios.

V2 añade la espera y el diagnóstico del publicador sin borrar el historial. Aplicarla antes de arrancar la nueva imagen. Compose ejecuta event-topology antes de Entrenamientos para dejar listas las colas del #17. El publicador queda activo por defecto y usa RABBITMQ_HOST, RABBITMQ_PORT, RABBITMQ_USER, RABBITMQ_PASSWORD, RABBITMQ_VHOST y RABBITMQ_EXCHANGE. TRAINING_OUTBOX_ENABLED=false permite detenerlo durante una intervención. /health sigue comprobando PostgreSQL. Si se interrumpe RabbitMQ, los eventos se conservan y el worker los vuelve a intentar cuando venza su espera.

V3 crea el catálogo T06, siembra sus 20 ejercicios y añade la referencia opcional a las sesiones. Aplicarla con la cuenta de migración antes de reconstruir el servicio. El rol de ejecución de Entrenamientos requiere `SELECT` e `INSERT` en `exercise_catalog` para consultar y registrar ejercicios personalizados. Ver el [contrato del catálogo](../../../docs/contracts/API_CONTRACTS.md#catálogo-de-ejercicios).

V4 añade la tabla de plantillas de T07. Aplicarla antes de arrancar la nueva imagen. El rol de Entrenamientos necesita `SELECT`, `INSERT` y `UPDATE` en `routine_templates`. La programación desde una plantilla reutiliza el planificador y guarda sesiones independientes. Ver el [contrato de plantillas](../../../docs/contracts/API_CONTRACTS.md#plantillas-de-rutinas).

Para ver pendientes, filtrar training_outbox por published_at IS NULL. Los campos attempts, next_attempt_at y last_error permiten diagnosticar la espera. Los cuerpos permanecen en la base para la reconciliación de cierres.

## Ensayo del historial

Usar una copia aislada del origen y una base de ensayo vacía con V1 ya aplicada. Detener escrituras durante el ensayo. Definir los servicios de conexión origen_ensayo y training_ensayo en la configuración privada de PostgreSQL. Ejecutar desde una carpeta privada fuera del repositorio con las herramientas de PostgreSQL.

```powershell
pg_dump --dbname=service=origen_ensayo --data-only --no-owner --no-privileges --table=public.training_plans --table=public.training_pauses --table=public.routine_quests --table=public.quest_exercises --file=training.sql
if ($LASTEXITCODE -eq 0) {
  psql -X --dbname=service=training_ensayo --single-transaction -v ON_ERROR_STOP=1 -f training.sql
}
```

El volcado usa columnas explícitas y conserva IDs, orden, estados, fechas, claves de reintento y ejecuciones. Las revisiones históricas comienzan en cero. Comparar conteos por atleta, ejercicios, pausas y cierres antes del corte. No se generan recompensas retroactivas. No repetir el volcado sobre un destino con datos. Proteger y retirar el archivo de ensayo al finalizar.

## Acuerdos pendientes de integración

- #13. GET /internal/auth/validate con Bearer devuelve userId y username. El servicio ignora la identidad enviada por Flutter.
- #9 y #14. Se cuentan ejercicios con las series objetivo alcanzadas. Se acepta exactamente el 80 %. Una fecha futura bloquea registro y cierre según America/Guayaquil. Se conserva el registro tardío. Coordinar antes de exigir repeticiones.
- Contrato integrado con #14. PUT /internal/gamification/reservations/{questId} con `X-Service-Token` y cuerpo `{userId}` reserva por atleta y misión. 200 autoriza, 409 indica falta de HP y 503 impide cerrar. DELETE en la misma ruta con `?userId=...` libera ante rollback y responde 204. Ambos deben ser idempotentes. Si el resultado de la transacción es incierto, reconciliar antes de liberar. La reconciliación usa `/internal/training/quests/{id}/settlement`, protegida con el secreto interno.
- #5 y #17. El cierre devuelve recompensa pendiente. El publicador conserva eventId al reintentar y los consumidores deduplican. Ver [eventos](../../../docs/contracts/EVENTS.md).

## Perfil deportivo T18 integrado

GET/PUT `/api/athlete/profile` usa el dueño validado por el interceptor de T03, la misma base y transacciones. Las fuentes compartidas están en `backend/features/athlete-profile` y se importan mediante `ProfileModule`; no existe una segunda aplicación de Entrenamientos.

El perfil usa la migración de `classpath:db/profile` y el historial `profile_schema_history`, independientes de V1 de Entrenamientos. Ejecutar una vez el jar con `--profile.migrate-on-start=true --profile.exit-after-migrate=true --spring.main.web-application-type=none` utilizando la cuenta de migración sobre una base T03 preparada. En producción conservar Flyway y las migraciones del perfil desactivados en la cuenta de aplicación.

El contexto autorizado se lee mediante `/internal/training/profile-context/{userId}` con `TRAINING_PROFILE_CONTEXT_TOKEN`; este secreto no reemplaza `TRAINING_INTERNAL_TOKEN` usado por las reservas y otras lecturas. [Contrato completo](../../../docs/contracts/ATHLETE_PROFILE.md).

El Dockerfile ahora utiliza contexto `backend/` para compilar las fuentes compartidas. Desde la raíz: `docker build -f backend/services/training-service/Dockerfile -t level-training backend`; admite `--build-arg ARTIFACT_SOURCE=local` con `target/training-service.jar` ya compilado. Compose utiliza ese contexto automáticamente.
