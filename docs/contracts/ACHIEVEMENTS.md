# T19 · Logros deportivos

## Propiedad y reglas

Gamificación es dueño del catálogo y los desbloqueos en `level_gamification`. El núcleo `Achievements`/`AchievementService` y el puerto `AchievementStore` no importan Spring, HTTP, JDBC ni RabbitMQ. El adaptador JDBC guarda la evidencia y las insignias en la misma transacción del evento y su inbox. No se conceden XP, HP ni bonificaciones adicionales por una insignia.

| Código estable | Nombre | Condición verificable |
|---|---|---|
| FIRST_MISSION | Primera misión | Una `training.completed` liquidada con autorización de HP válida. El cierre parcial aceptado por las reglas actuales también cuenta. |
| FIRST_RECORD | Primer récord | Una misión liquidada mejora el volumen de una marca previa positiva y elegible. La primera referencia, un empate o un ejercicio incompleto no cuentan. Se utiliza el cálculo existente de Gamificación; no se confía en `isPersonalRecord` del cliente. |
| CONSISTENCY_7 | Constancia | Progreso confirma `bestDays >= 7` mediante una proyección válida y versionada. Son días de entrenamiento cumplidos según T15, no siete días obligatorios de ejercicio seguidos. Los días neutros conservan las reglas de Progreso. |
| COMEBACK | De vuelta | Una misión liquidada termina después de una pausa verificable de al menos un día de calendario en America/Guayaquil. |

Cada usuario obtiene cada código una sola vez. El UUID del logro se deriva de usuario/código y no cambia entre consultas o reintentos. `unlockedAt` es la primera fecha UTC en que Gamificación confirma el desbloqueo, no una fecha histórica inventada. `unlockedOn` es esa fecha convertida en el servidor a America/Guayaquil. Se conserva la primera fecha y evidencia; los logros no se revocan cuando después se pierde una racha.

### Regreso tras pausa

- `training.paused` aporta pauseId, start y end (nullable). `training.resumed` aporta pauseId y resumedOn. Se utilizan los eventos existentes de T03, sin cambiar el formato v1.
- Una pausa finita termina al concluir su fecha `end`, que es inclusiva. La primera misión elegible puede completarse desde las 00:00 del día siguiente en America/Guayaquil.
- Una reanudación manual cuenta desde el instante original `occurredAt`, siempre que `resumedOn` sea posterior a `start`. Una misión anterior ese mismo día no cuenta. Una pausa y reanudación del mismo día tampoco cuentan.
- Una pausa indefinida exige reanudación. Una cancelación o un descanso no sustituyen evidencia de pausa.
- Se conservan por separado ambos hechos, por lo que se admite reanudación antes de recibir pausa. Si la misión llega primero, su recompensa persistida permite evaluar el logro cuando llegue la evidencia restante.
- Repetir un pauseId con datos contradictorios se aísla como conflicto. No se cambia una pausa previamente confirmada para desbloquear una insignia.

Las recompensas importadas con `migrated=true` no reconstruyen logros: no certifican todas las condiciones originales. Tampoco se inventa una pausa anterior al despliegue cuyos eventos no recibió este consumidor. La lectura no escribe ni concede insignias; se evalúan al procesar nuevos hitos confirmados. Las métricas previas disponibles pueden mostrar progreso, mientras la insignia permanece pendiente de su evaluación por eventos.

## API y Flutter

`GET /api/player/achievements` se enruta desde el Gateway a Gamificación en modo `services`. Revalida un único Bearer con T13; nunca usa query userId, X-User-Id o un dueño del cuerpo. No existe POST/PUT para desbloquear desde Flutter. Respuesta 200 con `Cache-Control: no-store`:

```json
{
  "unlocked": 1,
  "total": 4,
  "percentage": 25,
  "timeZone": "America/Guayaquil",
  "achievements": [{
    "id": "UUID-estable-del-logro-para-este-usuario",
    "code": "FIRST_MISSION",
    "title": "Primera misión",
    "description": "Tu primer paso",
    "condition": "Completar una misión y confirmar su liquidación en Gamificación.",
    "unlocked": true,
    "unlockedAt": "2026-12-20T16:00:00Z",
    "unlockedOn": "2026-12-20",
    "current": 1,
    "target": 1
  }]
}
```

La respuesta real incluye las cuatro condiciones, incluso pendientes. Una insignia pendiente lleva fechas null. El porcentaje y conteo corresponden a insignias persistidas; `current/target` expresa progreso limitado al objetivo. 401 para sesión inválida o revocada, 503 si T13 está caído o el jugador aún se inicializa.

Flutter añade un panel de estadísticas en Atleta y la ruta protegida `/athlete/achievements`. La pantalla muestra condición, progreso y fecha de cada insignia, permite actualizar deslizando y mantiene sus errores separados del resto del perfil. Los datos y respuestas pendientes se descartan al cambiar de cuenta. Reutiliza TrainingApi y API_BASE_URL existentes.

## Mensajería y persistencia

El manifiesto de T17 añade `training.paused` y `training.resumed` a los bindings de Gamificación. Progreso y Notificaciones mantienen sus suscripciones. Las copias se regeneran con `node backend/infrastructure/rabbitmq/events.mjs copies write` y se verifican con `copies check`. No cambia la versión del sobre, el productor ni los identificadores.

El consumidor mantiene confirmación posterior al commit, reintentos acotados y cola de fallidos. El bloqueo de jugador serializa las escrituras y la restricción única `(user_id,code)` evita duplicados incluso con diferentes eventId para el mismo hito. Un fallo de la insignia revierte recompensa, XP, reserva e inbox; un reintento posterior puede completar todo.

V3 añade `game_achievements`, `game_achievement_pauses` y un índice de recompensas por usuario/fecha; conserva V1 y V2 sin cambios. No hay nuevas credenciales ni cambios de URLs o de datos deportivos de T18.

## Activación

1. Aplicar V3 con el perfil de migración de Gamificación y la cuenta de migraciones, siguiendo su README. En producción mantener `GAMIFICATION_RUN_MIGRATIONS=false` para el rol de aplicación.
2. Reconstruir y reiniciar Gamificación y Gateway; actualizar Flutter. El Dockerfile existente y `GAMIFICATION_ARTIFACT_SOURCE=local` incluyen el módulo.
3. Actualizar la topología de T17 o dejar que el nuevo consumidor declare sus bindings al conectar. No purgar las colas. Para una aplicación explícita: `docker compose --profile events run --rm event-topology topology apply`.
4. Usar el entorno integrado `ROUTING_MODE=services`: el monolito anterior no implementa este catálogo de logros basado en eventos.

## Verificación

- `AchievementRulesTest`: umbral 6/7/8, fechas, zona horaria, neutralidad de reanudación del mismo día, orden invertido y conflictos.
- `ServiceIntegrationIT`: PostgreSQL/RabbitMQ/T13/Gateway reales, propietario, récord real, duplicados, reordenamiento, fecha fin inclusiva, rollback, migración V1→V3, reinicio y logout.
- `frontend/test/achievements_test.dart`: transporte, aislamiento entre cuentas, condiciones/fechas a 360 px, errores, reintento y rutas protegidas.
- `gamification-service/scripts/verify.ps1`: empaquetado e imagen Docker con esquema migrado, rol DML y UID sin root. Usa recursos desechables y no lee `.env`.
