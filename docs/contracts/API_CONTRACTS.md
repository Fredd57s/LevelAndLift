# API de Flutter | Contrato de migración

Base de desarrollo por USB: `http://127.0.0.1:8080/api`. Las rutas de la tabla incluyen `/api`. Al usar `TrainingApi` se agrega solo el sufijo, por ejemplo `/ai/chat`. El Gateway conserva ruta y consulta. En modo legacy reenvía al monolito y en modo services selecciona el destino indicado por método y ruta exacta.

Usar JSON UTF-8, claves camelCase, fechas locales `YYYY-MM-DD` en `America/Guayaquil` e instantes UTC ISO 8601. Los identificadores nuevos son UUID representados como cadenas. Las claves de reintento son cadenas opacas. El usuario procede de la [sesión](AUTHENTICATION.md). Solo login y registro permiten acceso anónimo.

## Rutas iniciales y respuestas de éxito

| Método y ruta | Destino | Entrada | Respuesta |
|---|---|---|---|
| POST /api/auth/register | auth-service | username, password | 201 sesión |
| POST /api/auth/login | auth-service | username, password | 200 sesión |
| POST /api/auth/logout | auth-service | Bearer | 204 |
| GET /api/athlete/profile | training-service | Dueño desde Bearer | 200 perfil y versión |
| PUT /api/athlete/profile | training-service | Campos opcionales, sharedFields y version | 200 perfil; 409 versión obsoleta |
| GET /api/exercises | training-service | q, muscleGroup, equipment, type, publicOnly opcionales | 200 catálogo visible |
| GET /api/routine-templates | training-service | Sin cuerpo | 200 plantillas del atleta |
| POST /api/routine-templates | training-service | title y exercises, o sourceQuestId con title opcional | 201 plantilla |
| GET /api/routine-templates/{id} | training-service | Sin cuerpo | 200 plantilla |
| PUT /api/routine-templates/{id} | training-service | title, exercises, version | 200 plantilla revisada |
| POST /api/routine-templates/{id}/schedule | training-service | requestKey, version, fechas o recurrencia | 200 sesiones |
| GET /api/quests | training-service | Sin cuerpo | 200 lista de sesiones |
| POST /api/quests | training-service | title, exercises, scheduledDate | 201 sesión |
| PUT /api/quests/{questId}/exercises/{exerciseId} | training-service | sets, reps, weightKg | 204 |
| POST /api/quests/complete | training-service | questId | 200 confirmación |
| POST /api/planning/schedule | training-service | Plan por fechas o recurrencia | 200 lista de sesiones |
| POST /api/planning/copy-week | training-service | requestKey, sourceWeek, weeks | 200 lista de sesiones creadas |
| PUT /api/planning/session | training-service | questId y cambios | 200 lista de sesiones afectadas |
| POST /api/planning/pause | training-service | end, reason | 200 pausa |
| POST /api/planning/resume | training-service | Sin cuerpo | 200 objeto con message |
| GET /api/player/stats | gamification-service | Aceptar userId legado, resolver por sesión | 200 jugador |
| GET /api/player/achievements | gamification-service | Dueño desde Bearer | 200 catálogo, fechas y estadísticas de logros |
| GET /api/player/rewards | gamification-service | Dueño desde Bearer; sin cuerpo | 200 objeto con pendingCount; Cache-Control: no-store |
| POST /api/player/recover | gamification-service | Sin cuerpo | 200 jugador |
| GET /api/progression | progress-service | Sin cuerpo | 200 resumen |
| GET /api/progression/analytics | progress-service | start, end, groupBy, ejercicio opcional y paginación | 200 métricas, gráfico, historial y comparación por dueño |
| POST /api/progression/recommendation | ai-service | questId y exercise opcionales | 200 sugerencia |
| POST /api/ai/chat | ai-service | messages, conversationId opcional | 200 answer y conversationId |
| GET /api/ai/conversations | ai-service | limit y offset opcionales | 200 lista del atleta |
| GET /api/ai/conversations/{id} | ai-service | Sin cuerpo | 200 conversación con mensajes |
| DELETE /api/ai/conversations/{id} | ai-service | Sin cuerpo | 204 conversación borrada |
| POST /api/ai/routine-draft | ai-service | goal, weekdays y equipment opcionales | 200 borrador |
| GET /api/notifications | notification-service | Sin cuerpo | 200 lista de avisos |
| PUT /api/notifications/{id}/read | notification-service | Sin cuerpo | 204 |
| GET /api/notifications/unread-count | notification-service | Sin cuerpo | 200 objeto con unreadCount |
| GET /api/notifications/preferences | notification-service | Sin cuerpo | 200 preferencias |
| PUT /api/notifications/preferences | notification-service | Preferencias completas | 200 preferencias |

Las respuestas 204 llevan cuerpo vacío.

## Catálogo de ejercicios

`GET /api/exercises?q=biceps&muscleGroup=ARMS&equipment=DUMBBELLS&type=STRENGTH` busca por nombre sin distinguir mayúsculas ni tildes y combina los filtros presentes. Devuelve hasta 50 entradas con `id`, `name`, `muscleGroup`, `equipment`, `type` y `custom`. Incluye el catálogo común y los ejercicios personalizados del atleta autenticado.

`publicOnly=true` limita la respuesta al catálogo común. IA usa esa opción para preparar borradores.

En el cuerpo de planificación, un ejercicio del catálogo se envía como `{"catalogId":"d3439c8f-6f4b-4640-8b1d-240779690011","sets":3,"reps":10,"weightKg":8}`. El servicio valida que la entrada sea visible y copia su nombre en la sesión. Si llega un nombre y se omite `catalogId`, el servicio registra o reutiliza ese ejercicio personalizado dentro de la misma transacción. Sus filtros inicialmente tienen el valor `UNSPECIFIED`.

Cada ejercicio de una misión conserva `id` para registrar la ejecución y expone `catalogId` para identificar el mismo movimiento en distintas sesiones. Los históricos mantienen sus datos y pueden tener `catalogId: null`. El campo también viaja cuando existe en `training.completed` y la lectura interna de proyección.

## Plantillas de rutinas

Una plantilla contiene `id`, `title`, `exercises` y `version`. Guarda solo los objetivos y las referencias de catálogo, con el mismo formato de objetivos que el planificador. Al crear desde `sourceQuestId`, Entrenamientos copia los objetivos de la misión del atleta. Las plantillas y las misiones ajenas devuelven 404.

Para programar, enviar `{"requestKey":"plantilla-enero-1","version":1,"dates":["2027-01-04","2027-01-06"]}` a `/api/routine-templates/{id}/schedule`. También admite los campos de recurrencia del planificador. Cada sesión recibe sus propios ejercicios y registros de ejecución. Una edición de la plantilla incrementa su versión y las sesiones ya creadas conservan sus objetivos.

La edición y una nueva programación con una versión obsoleta devuelven 409. Repetir una programación exitosa con la misma clave, plantilla, versión y fechas devuelve las mismas sesiones, incluso si la plantilla se editó después. Cambiar la carga útil con la misma clave devuelve 409.

## Borrador de rutina con IA

`POST /api/ai/routine-draft` acepta un objeto como `{"goal":"STRENGTH","weekdays":[1,3],"equipment":["DUMBBELLS"]}`. Los campos omitidos usan las preferencias autorizadas del perfil deportivo. Sin esas preferencias se propone actividad general con peso corporal los lunes, miércoles y viernes. Los días son ISO y las preferencias explícitas solo se aplican a esa solicitud.

Devuelve `title`, `weekdays` y hasta seis `exercises`, cada uno con `catalogId`, `name`, `sets`, `reps` y `weightKg`. IA valida el JSON de Ollama, verifica que la selección pertenezca al catálogo común y deja el peso en cero para la revisión. Un borrador inválido devuelve 502, Ollama indisponible devuelve 503 y el modelo ocupado devuelve 429.

Flutter carga la propuesta en el mismo formulario de planificación. El atleta puede ajustar ejercicios, objetivos y fechas. Al pulsar **Confirmar y programar**, Flutter envía los datos revisados a `POST /api/planning/schedule` con su clave de reintento. La generación no persiste el borrador ni crea sesiones.

## Planificación y ejecución

Ejemplo de programación recurrente. Las fechas del ejemplo deben ajustarse al día de la prueba.

```json
{
  "requestKey": "demo-plan-1",
  "title": "Piernas",
  "exercises": [{"name":"Sentadilla","sets":3,"reps":10,"weightKg":20}],
  "start": "2027-01-04",
  "end": "2027-01-31",
  "weekdays": [1,3,5],
  "intervalWeeks": 1
}
```

- Para fechas concretas, sustituir start, end, weekdays e intervalWeeks por `"dates":["2027-01-04","2027-01-06"]`. Lunes es 1 y domingo 7. Admitir de 1 a 50 ejercicios y fechas desde hoy hasta dentro de un año.
- Al crear o copiar, repetir la misma clave y contenido devuelve el resultado previo. Cambiar el contenido con la misma clave da 409. Copiar admite entre 1 y 52 semanas y un máximo de 366 sesiones.
- Editar acepta date, title, exercises, futureSeries y cancel. Los dos indicadores predeterminados son falsos. Proteger sesiones completadas y ejercicios con registros.
- Para pausar, usar por ejemplo `{"end":null,"reason":"AGENDA"}`. Admitir PERSONAL, HEALTH o AGENDA. El fin es inclusivo y null indica pausa indefinida. Devolver id, ownerId, start, end y reason. Reanudar afecta a las sesiones pausadas desde hoy.

Ejemplo de sesión devuelta en el listado. Los campos de calendario y finalización admiten null para datos históricos o pendientes.

```json
{
  "questId":"41afce64-b321-42bf-9100-292dc58653ab",
  "planId":"093f4bd1-8e01-4dc3-834e-c0c397028a6b",
  "title":"Piernas",
  "scheduledDate":"2027-01-04",
  "originalScheduledDate":"2027-01-04",
  "completedAt":null,
  "status":"PENDING",
  "baseXpReward":1000,
  "exercises":[{"id":"ce24be72-bec4-483e-9ba2-3d61062731db","name":"Sentadilla","targetSets":3,"targetReps":10,"targetWeightKg":20,"completedSets":0,"completedReps":0,"completedWeightKg":0}]
}
```

Estados válidos: PENDING, IN_PROGRESS, PARTIAL, FAILED, COMPLETED, PAUSED y CANCELLED. El PUT sustituye los valores realizados, por ejemplo `{"sets":3,"reps":10,"weightKg":20}`. Entrenamientos bloquea el registro y el cierre en sesiones futuras, pausadas, canceladas o completadas. Cerrar exige al menos 80 % de ejercicios con sus series objetivo alcanzadas. Flutter usa la misma regla y la fecha de America/Guayaquil para habilitar los controles.

Tras una respuesta incierta, Misiones permite consultar los ejercicios y sesiones guardados mediante `GET /api/quests`. La consulta conserva los datos que el atleta estaba editando. Un reintento de planificación conserva la clave cuando el contenido de la solicitud sigue igual.

Al cerrar, aceptar el cuerpo legado con userId e isPersonalRecord, pero obtener la identidad de la sesión y calcular el récord en el servidor. El monolito devuelve texto en éxito y algunos errores. En el destino, conservar 200 al confirmar la misión y usar un mensaje que distinga recompensas pendientes. Ver [eventos](EVENTS.md).

## Lecturas compartidas

- **Jugador.** Devolver level, xp, hp, rank, streakDays, totalPersonalRecords y compliance. Gamificación conserva la última proyección de cumplimiento recibida de Progreso.
- **Resumen.** Progreso devuelve las claves del ejemplo. Integra pausas desde los eventos y consulta a IA para sugerencias. Si IA no está disponible, incluir aiAvailable=false y los últimos resultados conocidos o una lista vacía. IA consulta métricas de Progreso mediante una lectura interna sin sugerencias para evitar recursión.
- **Aviso.** Cada elemento contiene id, ownerId, message, createdAt y read. Orden descendente por fecha.
- **Sugerencia.** Devolver id, ownerId, questId opcional, fingerprint, title, recommendation y createdAt. Reutilizar una sugerencia idéntica del día y limitar las nuevas a diez por usuario y día.
- **Chat.** Enviar `{"messages":[{"role":"user","content":"¿Cómo organizo tres días?"}]}`. Recibir `{"answer":"¿Cuánto tiempo tienes por sesión?"}`. Alternar user y assistant, comenzar y terminar con user, hasta once mensajes. El servidor controla el mensaje de sistema.

```json
{
  "today":"2027-01-04",
  "timeZone":"America/Guayaquil",
  "compliance":{"currentDays":0,"bestDays":0,"currentWeeks":0,"bestWeeks":0,"completedDaysThisWeek":0,"plannedDaysThisWeek":3,"pausedSessionsThisWeek":0,"rescheduledSessionsThisWeek":0},
  "stagnatedExercises":[],
  "pauses":[],
  "suggestions":[],
  "aiAvailable":true
}
```

## Fallos y tiempos

En los servicios nuevos devolver al menos `{"message":"La sesión está pausada"}`. Conservar 400 para formato o datos inválidos, 401 para sesión inválida, 403 para permisos insuficientes, 404 para recurso ausente o ajeno, 409 para conflicto de estado, 429 para límites, 500 para error interno, 503 para indisponibilidad y 504 para espera agotada en el Gateway. Normalizar errores de validación de FastAPI a este formato.

Ajustar los límites por operación. Para el chat, prever 90 segundos para Ollama, 100 en el Gateway y 110 en Flutter. Para escrituras con respuesta incierta, consultar el estado antes de repetir y conservar la clave de reintento cuando exista.

Las preferencias y recordatorios de #16 se detallan en [NOTIFICATIONS.md](NOTIFICATIONS.md) para la integración móvil de T22.

El perfil y los permisos de contexto de #18 se detallan en [ATHLETE_PROFILE.md](ATHLETE_PROFILE.md). IA consulta el contexto autorizado en cada solicitud y renueva el historial usado por el modelo cuando cambia la revisión del perfil.

Los logros T19, sus condiciones y su evaluación idempotente se detallan en [ACHIEVEMENTS.md](ACHIEVEMENTS.md).

Las consultas por periodo y ejercicio de T20 se detallan en [ADVANCED_STATISTICS.md](ADVANCED_STATISTICS.md). La ausencia de registros usa null/hasRecords=false; no se mezcla volumen con carga y repeticiones sin carga.

El panel de Inicio/Progreso, sus fuentes, reintentos y la semántica de recompensas pendientes se describen en [SPORTS_DASHBOARD.md](SPORTS_DASHBOARD.md).

La integración de ficha de Atleta, recuperación diaria, bandeja y preferencias se describe en [ATHLETE_NOTIFICATIONS.md](ATHLETE_NOTIFICATIONS.md). T22 reutiliza los contratos existentes, sin endpoints ni migraciones nuevos.
