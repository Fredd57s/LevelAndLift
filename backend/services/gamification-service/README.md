# Gamificación — issue #14

Servicio Java 21 / Spring Boot en 8083. Extrae el perfil RPG del monolito: nivel, XP residual, HP, rango, récords, recuperación y copia del cumplimiento de T15. El núcleo y los puertos no importan Spring, JDBC ni RabbitMQ. Los adaptadores resuelven HTTP, PostgreSQL y mensajería. T19 incorpora catálogo de logros, persistencia y consulta para Flutter, conservando el emisor de autenticación y el modo de enrutamiento.

## Reglas conservadas

- Jugador nuevo: nivel 1, XP 0, HP 100, NOVICE. Un registro duplicado nunca reinicia un jugador existente.
- Incumplimiento: −15 HP, mínimo 0, una vez por usuario/día de negocio; T15 decide si corresponde incumplimiento. Pausas, descansos y cancelaciones no generan penalizaciones locales.
- Recuperación: +25 HP, máximo 100, una vez al día en America/Guayaquil. HP completo o una segunda recuperación del día devuelven 409. No hay recuperación automática por reloj.
- Con HP 0 se rechaza una autorización nueva. La reserva conserva la decisión: una penalización posterior no invalida un entrenamiento ya autorizado y confirmado.
- Récord por ejercicio normalizado con trim y minúsculas, comparando peso × series × repeticiones con el máximo histórico positivo. La primera marca establece referencia; no recibe bonificación. Solo ejercicios cumplidos disparan récord. Como en el monolito, todos los resultados de sesiones cerradas alimentan la referencia histórica.
- Una misión con uno o varios récords incrementa el contador una vez y recibe +50 % de XP base, truncando la fracción. La liquidación se serializa por jugador; los récords se deciden contra las marcas ya liquidadas/importadas.
- Cada nivel requiere nivel × 1000 XP. Se descuentan los umbrales sucesivos; cada subida restaura HP a 100. Se publica un evento por nivel alcanzado.
- NOVICE → ATHLETE: nivel ≥5 y ≥3 misiones con récord. ATHLETE → GLADIATOR: nivel ≥15 y ≥10. Conserva la promoción de un escalón por cierre de la implementación original.
- T15 es propietario de rachas/cumplimiento. Se conserva la última proyección confirmada y se ignoran revisiones antiguas. Un salto exige consultar una instantánea de T15 antes de sobrescribirla.

## HTTP y seguridad

| Método | Ruta | Resultado |
|---|---|---|
| GET | `/api/player/stats` | 200 jugador; 503 mientras se inicializa |
| POST | `/api/player/recover` | 200 jugador; conflicto 409 |
| PUT | `/internal/gamification/reservations/{questId}` | 200 autorización idempotente |
| DELETE | `/internal/gamification/reservations/{questId}?userId=...` | 204 liberación idempotente; 409 si ya liquidada |
| GET | `/health` | 200 esquema accesible; 503 indisponible |

Las rutas públicas exigen un único Bearer validado en T13 en cada solicitud, incluso si el Gateway ya lo validó. Nunca se usa X-User-Id ni el userId de consulta para determinar la identidad. Sesiones revocadas/vencidas dan 401; fallos de T13 cierran el acceso con 503. Las estadísticas conservan level, xp, hp, rank, streakDays, totalPersonalRecords y compliance; incluyen fechas y revisión de cumplimiento.

Las rutas internas no se publican en el Gateway. Exigen `X-Service-Token` coincidente con `GAMIFICATION_INTERNAL_TOKEN` usando comparación constante; una clave ausente en configuración produce 503. T03 valida la titularidad y envía `{"userId":"UUID-del-atleta"}` en PUT. No enviar esta clave a Flutter. Ver los detalles y los extremos pendientes de integrar en [el contrato T03/T14/T15](../../../docs/contracts/GAMIFICATION.md).

## Transacciones e idempotencia

Cada evento válido guarda la mutación del jugador, inbox, claves de negocio y outbox en la misma transacción. El consumidor confirma el mensaje solo después del commit. PostgreSQL bloquea la fila del jugador durante cada escritura. Hay restricciones únicas por questId, usuario/día y consumidor/eventId; un cambio de eventId tampoco duplica el efecto. Reutilizar una misión con otro contenido o un eventId con otro mensaje se aísla como conflicto.

La misión confirmada liquida la reserva AUTHORIZED y pasa a SETTLED. RELEASED permite volver a solicitar autorización comprobando HP. Un cierre sin autorización activa se reintenta y finalmente se aísla para reconciliación, sin regalar XP. DELETE solo corresponde a un fallo confirmado del cierre; un timeout incierto exige consultar el estado de Entrenamientos.

El reconciliador consulta reservas pendientes de más de cinco minutos mediante el puerto TrainingStatus. COMPLETED debe incluir el evento canónico original y se procesa con la misma inbox. PENDING o una dependencia caída conservan la reserva. Solo CANCELLED/FAILED con closureFinal=true permiten liberar automáticamente: T03 debe garantizar que ese resultado excluye un commit posterior del mismo intento. Nunca se liberan reservas por una simple expiración local.

## RabbitMQ, T05 y T17

Vhost `levelandlift`, exchange durable topic `levelandlift.events`. Cola durable propia `gamification-service.events`, enlaces:

- user.registered (T13): inicializa únicamente si no existe.
- training.completed (T03): liquida la recompensa autorizada.
- progress.missed (T15): aplica una penalización por usuario y fecha pasada.
- progress.compliance (T15): mantiene la proyección versionada.

Acepta el sobre v1 de EVENTS.md, verifica productor/tipo y no guarda credenciales. Para cierres parciales, cada ejercicio debe incluir targetSets o eligibleForRecord; el ejemplo de cierre completo existente sigue siendo válido. Sin ese dato no se puede preservar la elegibilidad de récord de los ejercicios incompletos: se aísla el mensaje en vez de adivinar.

Reintentos de errores transitorios mediante tres colas durables con esperas de 1, 5 y 15 segundos y entrega persistente. Un exchange directo privado reenvía solo a este consumidor; no vuelve a difundir a los demás servicios. El envío al reintento/fallidos se confirma y exige enrutamiento antes de confirmar el original. Errores incompatibles/conflictos, o intentos agotados, quedan en `gamification-service.failed`, con eventId, cuerpo original y motivo en cabeceras. Los logs no imprimen cuerpos, tokens ni contraseñas.

Se publican player.level-up y player.record mediante outbox, JSON UTF-8 persistente, mandatory y publisher confirms. Los reintentos conservan eventId; sus UUID se derivan de usuario/nivel o misión/ejercicio. La publicación espera hasta 300 segundos entre fallos. T16/T17 deben crear su cola durable y binding de player.#; sin consumidor enlazado, la fila permanece pendiente. Los receptores deben deduplicar. Una caída del broker conserva la outbox y permite las operaciones HTTP que dependan solo de datos locales. `/health` mide PostgreSQL; la disponibilidad de mensajería se observa en logs y filas pendientes, sin fingir que un broker caído detiene la persistencia local.

## Persistencia, despliegue y migraciones

Destino exclusivo: `level_gamification`; usar `GAMIFICATION_DB_URL` JDBC TLS, `GAMIFICATION_DB_USER` y `GAMIFICATION_DB_PASSWORD`. No apuntar Flyway a la base del monolito o de Autenticación.

- V1: game_players, game_reservations, game_rewards, game_missed_days, game_records, game_inbox y game_outbox.
- V2: game_import_runs para auditoría de importaciones.

Con un rol de ejecución limitado a DML, aplicar primero migraciones desde el anfitrión. Configurar GAMIFICATION_MIGRATION_USER/PASSWORD solo si se utiliza un propietario distinto; no cargar valores vacíos como credenciales efectivas. El perfil migrate termina tras migrar:

```powershell
java -jar backend/services/gamification-service/target/gamification-service.jar --spring.profiles.active=migrate
```

Compose fija GAMIFICATION_RUN_MIGRATIONS=false y no transmite credenciales de migración al contenedor. El Dockerfile compila con Maven por defecto, ejecuta Java con UID 10001 y verifica /health. GAMIFICATION_ARTIFACT_SOURCE=local permite usar el jar compilado en el anfitrión. Solo el Gateway publica un puerto al anfitrión.

```powershell
docker compose --profile auth --profile gamification up -d --build --wait
```

Mantener ROUTING_MODE=legacy hasta que estén listos los otros dominios y se haya ensayado el corte. El ejemplo inicia los dos servicios sin cambiar la identidad ni el emisor de la app actual.

## Importación del monolito

1. Respaldar/restaurar una copia aislada y detener escritores durante el corte.
2. Migrar el esquema destino; configurar temporalmente LEGACY_DB_URL/USER/PASSWORD con un rol de solo lectura sobre players, routine_quests y quest_exercises.
3. Ejecutar el perfil que termina después de importar:

```powershell
java -jar backend/services/gamification-service/target/gamification-service.jar --spring.profiles.active=import-legacy
```

El importador lee un snapshot REPEATABLE READ, copia IDs, XP, HP, nivel, rango, récords, racha y fechas, y confirma todo el destino junto con una auditoría. El origen no se modifica. Rechaza IDs incompatibles, datos inválidos o perfiles destino distintos. No reinicia perfiles al recibir user.registered después de importar.

Importa todas las misiones históricas COMPLETED como recompensas ya liquidadas (sin sumar XP otra vez), referencias máximas de ejercicios y los días con inactivity_reviewed. Los días revisados incluyen días neutros: su marca impide volver a revisar el pasado. Como el esquema legacy no conserva el XP concedido por misión, awarded_xp=0 y migrated=true son marcadores de auditoría, no una reconstrucción de ese valor. No se emiten notificaciones históricas ni se reconstruyen logros de #19 aquí. T15 importa sus marcas y reconstruye el cumplimiento por separado.

Repetir la misma copia, antes de abrir tráfico, conserva resultados y no duplica marcas. Una fila inválida revierte toda la transacción destino. No se ejecutó esta operación sobre Neon ni sobre datos reales durante el desarrollo.

## Verificación

```powershell
.\backend\mvnw.cmd -f backend/services/gamification-service/pom.xml test
.\backend\services\gamification-service\scripts\verify.ps1
```

El verificador requiere JDK 21 y Docker Desktop Linux. Crea PostgreSQL/RabbitMQ y dos bases separadas de prueba, usa credenciales efímeras, empaqueta T13 y el Gateway, ejecuta las pruebas del servicio y construye/arranca la imagen con un rol PostgreSQL DML y usuario Linux sin root. Comprueba también el perfil migrate. No lee .env ni utiliza bases privadas; limpia solo sus recursos etiquetados. Admite -MavenCommand y -SkipImage.

Las integraciones ejecutan T13, Gateway, PostgreSQL y RabbitMQ reales. La suite aislada de T14 simula los extremos HTTP de T03/T15. La verificación conjunta con T15 real se ejecuta desde `progress-service/scripts/verify.ps1`; los extremos de T03 continúan pendientes de su implementación. Se prueban duplicados concurrentes, HP 0, bonificación/récords, recuperación, revocación, reinicio, caída del broker/BD, publicación y redelivery, aislamiento de inválidos, agotamiento de reintentos, importación/rollback/actualización de esquema y reconciliación.

## Integración de eventos #17

La topología/versiones se leen del recurso generado desde [el contrato común y su guía de operación](../../infrastructure/rabbitmq/README.md). La verificación conjunta de reinicio tras commit sin ack, fallidos observables y replay dirigido se ejecuta desde `backend/infrastructure/rabbitmq/scripts/verify.ps1`. Las cabeceras antiguas de reintento se conservan junto con el diagnóstico uniforme de #17.

## Logros T19

Se implementan Primera misión, Primer récord, Constancia y De vuelta. Se evalúan dentro de la transacción del evento, usando evidencia de misiones liquidadas, proyecciones de Progreso y pausas/reanudaciones de T03. Las insignias no añaden XP ni HP. El catálogo completo con fecha, condición y progreso se ofrece por `GET /api/player/achievements`, protegido por la sesión del dueño.

V3 añade las tablas de logros y pausas verificadas. Aplicar con la cuenta de migración antes de arrancar el rol de aplicación con `GAMIFICATION_RUN_MIGRATIONS=false`. Los nuevos bindings de Gamificación son `training.paused` y `training.resumed`; los declara el consumidor actualizado o el comando `event-topology topology apply`. No hay cambios en el formato v1 ni nuevas credenciales.

Las fechas y el mínimo de pausa se definen por America/Guayaquil. Un logro solo se desbloquea una vez y conserva la primera fecha de confirmación. No se inventan logros de importaciones históricas. [Contrato y condiciones completas](../../../docs/contracts/ACHIEVEMENTS.md).
