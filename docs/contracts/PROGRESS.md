# Progreso | T03, T05, T14, T15, T16 y T17

T15 implementa el servicio progress-service (FastAPI/PostgreSQL, 8084), los consumidores y los productores del contrato v1. T13, T14 y Gateway están disponibles y se prueban como procesos reales. Los extremos siguientes de T03 y de IA deben incorporarse/confirmarse en sus ramas; se prueban aquí con simuladores. No se afirma una integración desplegada con servicios ausentes.

## Entradas y revisiones

Mantener el sobre de [EVENTS.md](EVENTS.md), source=training-service, version=1, eventId estable y data.userId. Cada sesión tiene questId y revision creciente desde 1. scheduled/rescheduled incluyen scheduledDate, status y title; rescheduled conserva originalScheduledDate. cancelled usa estado CANCELLED. completed incluye fecha e instante de cierre, completionRate y resultados; para cierres parciales incluir targetSets o eligibleForRecord, conforme a [Gamificación](GAMIFICATION.md).

paused: pauseId, start, end inclusivo/null, reason (PERSONAL/HEALTH/AGENDA) y sessions con questId, revision, scheduledDate y status. resumed: pauseId, resumedOn y sessions equivalentes. Cada cambio de sesión aumenta su revisión. No reenviar la misma revisión con otro contenido. Los mensajes antiguos se reconocen sin revertir la proyección; las pausas mantienen además el orden de occurredAt para su metadata.

## Consultas requeridas en T03

Por la red privada, X-Service-Token igual al secreto compartido con T14/T15:

| Método y ruta | Uso | Respuesta 200 |
|---|---|---|
| GET /internal/training/quests/{questId}/projection | Reconciliar saltos de revisión/misiones movidas | Instantánea canónica completa de la sesión |
| GET /internal/training/users/{userId}/days/{date} | Confirmar incumplimientos y semanas comparables | userId, date, finalized, sessions |

Instantánea de sesión:

```json
{"userId":"550e8400-e29b-41d4-a716-446655440000","questId":"41afce64-b321-42bf-9100-292dc58653ab","revision":2,"scheduledDate":"2027-01-04","originalScheduledDate":"2027-01-04","status":"COMPLETED","title":"Piernas","completedAt":"2027-01-04T20:30:00Z","completionRate":1,"exercises":[{"name":"Sentadilla","sets":3,"reps":10,"weightKg":20,"targetSets":3}]}
```

Una instantánea para un salto debe alcanzar al menos la revisión recibida. Validar titularidad, estado y coherencia; T15 rechaza respuestas atrasadas, de otro propietario o que contradigan una revisión confirmada. No se inventa una proyección a partir de un evento parcial posterior.

Instantánea diaria: `{"userId":"UUID","date":"2027-01-04","finalized":true,"sessions":[instantaneas-completas]}`. Incluir todas las sesiones actuales de esa fecha, también PAUSED y CANCELLED; descanso auténtico: lista vacía. Debe proceder de una lectura consistente del propietario, no de otra proyección atrasada. finalized=true garantiza que los cierres aplicables son visibles y la clasificación histórica no cambiará por un evento pendiente. Cambios retroactivos posteriores a una evaluación confirmada requieren acordar un evento de compensación antes de habilitarlos; T15 no suma/resta HP para adivinar correcciones.

Si un día aún no es fiable, finalized=false o 503. T15 conserva la evaluación pendiente, con periodo de gracia hasta las 00:10 del día siguiente en America/Guayaquil. El worker recupera días pendientes tras reinicios. No genera penalizaciones desde una lectura de Flutter sin confirmación del día.

## Reglas y publicaciones

progress.compliance: userId, revision por usuario y las ocho claves de compliance del resumen público. T15 incrementa revision al cambiar el resumen y conserva revisiones en PostgreSQL. T14 consume mediante su inbox y obtiene instantáneas reales en GET /internal/progress/compliance/{userId}, con X-Service-Token.

progress.missed: userId y scheduledDate. Un único evento por usuario/día, solo para días pasados confirmados con alguna sesión activa no completada a tiempo. Descansos, pausas y cancelaciones son neutros. Dos misiones incumplidas del mismo día no causan dos penalizaciones. T14 aplica su clave de negocio además del eventId estable.

progress.stagnated: userId, exercise normalizado y weekStart (lunes de la semana de evaluación). Añade metric=VOLUME o REPETITIONS y weeks con tres pares weekStart/value. Se publica después de confirmar todos los días de las tres semanas anteriores o importar sus marcas revisadas. Una semana incompleta, ausente o con unidades mezcladas no establece estancamiento. Los ejercicios sin carga usan series × repeticiones; con carga usan peso × series × repeticiones. T16/T17 crean una cola/binding durable independiente para progress.stagnated y deduplican consumidor/eventId.

## Flutter e IA

GET /api/progression conserva el contrato público existente, valida el Bearer en T13 y resuelve el usuario desde la sesión. Devuelve today, timeZone, compliance, stagnatedExercises, pauses, suggestions y aiAvailable. También incluye revision, métricas por ejercicio y hasta cinco sesiones completadas recientes.

GET /internal/progress/metrics/{userId}, con X-Service-Token, expone métricas para IA sin consultar sugerencias. T04 puede consumirlo sin crear un ciclo de peticiones. El cliente de T15 espera GET /internal/ai/suggestions/{userId}, con la misma autenticación privada: lista de sugerencias con ownerId del usuario consultado. Este extremo queda pendiente de T04. Si falla IA, se conservan las métricas y la última lista válida persistida; aiAvailable=false.

## Operación y migración

Cola durable propia progress-service.events, reintentos privados 1/5/15 segundos y progress-service.failed. Acuse solo tras commit o reenvío confirmado a retry/fallidos. Replay autorizado: mantener el cuerpo/eventId originales y dirigir solo al consumidor afectado. Outbox persistente con mandatory, confirms e IDs estables. Un mensaje incompatible no bloquea el siguiente válido.

T15 importa sesiones, resultados, pausas, racha conocida y marcas legacy inactivity_reviewed en una transacción destino desde un snapshot de solo lectura. Los IDs y valores nulos históricos se conservan. La importación no publica nuevas penalizaciones/alertas; T14 debe importar sus marcas equivalentes. Mantener escritores antiguos detenidos durante el corte, comparar conteos y ensayar antes en una copia aislada. La base propia es level_progress y la cuenta de ejecución carece de DDL; las credenciales del propietario de migraciones no se transmiten por Compose.
