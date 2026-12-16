# Gamificación | T03, T05, T13, T14, T15 y T17

Este documento fija el lado implementado por #14. Los PUT/DELETE de reservas mantienen las rutas propuestas entre los equipos. Los campos de elegibilidad para cierres parciales, la autenticación de llamadas internas y las consultas de reconciliación siguientes deben incorporarse/confirmarse en T03/T15: la consulta de cumplimiento de T15 ya está implementada en progress-service; los extremos de T03 siguen pendientes. No constituyen evidencia de una integración conjunta ya desplegada.

## Autorización antes del commit (T03 → T14)

Por la red privada, con X-Service-Token configurado como GAMIFICATION_INTERNAL_TOKEN:

```http
PUT /internal/gamification/reservations/{questId}
Content-Type: application/json
X-Service-Token: <secreto-de-servicios>

{"userId":"550e8400-e29b-41d4-a716-446655440000"}
```

200 devuelve questId, userId, reservationId, status, authorizedAt y updatedAt. UUID reservationId estable por misión. AUTHORIZED y SETTLED se devuelven sin repetir efectos. HP=0 rechaza nuevas autorizaciones con 409. Jugador aún no inicializado o dependencia local caída: 503. Propietario distinto: 404/409. T03 es responsable de comprobar que el atleta autenticado es titular y que el estado, fecha y cumplimiento permiten cerrar.

Si T03 confirma el cierre, guarda training.completed en su outbox en el mismo commit. El éxito HTTP puede indicar recompensa pendiente. No liberar por pérdida de respuesta: consultar el commit canónico.

Ante fallo confirmado de la transacción:

```http
DELETE /internal/gamification/reservations/{questId}?userId=550e8400-e29b-41d4-a716-446655440000
X-Service-Token: <secreto-de-servicios>
```

204 tanto si no existe como si ya está liberada; 409 si está liquidada. No elimina auditoría. La autorización no consume HP ni congela futuras penalizaciones: conserva la decisión de acceso tomada con HP>0 para liquidar aunque después llegue un incumplimiento.

## Evento de cierre (T03 → T05 → T14)

Conservar el sobre y los campos de [EVENTS.md](EVENTS.md). El evento debe contener resultados reales del servidor, no isPersonalRecord enviado por Flutter. Mantener eventId y completedAt al reenviar. Una recompensa por questId; otra revisión no concede XP adicional y un cambio de resultado de una misión ya liquidada da conflicto para revisión manual.

Para conservar los récords de ejercicios cumplidos en sesiones parciales, incluir targetSets por ejercicio, o eligibleForRecord calculado por T03:

```json
{"name":"Sentadilla","sets":2,"reps":10,"weightKg":20,"targetSets":3}
```

Ese ejercicio no dispara récord, aunque su volumen sí alimenta la referencia histórica de la sesión cerrada, como en el monolito. Un evento con completionRate=1 admite el ejemplo mínimo existente; con completionRate<1 se exige la elegibilidad explícita de cada ejercicio. Límites: 1–50 ejercicios, sets 0–100, reps 0–1000, peso finito 0–2000, baseXp 0–1000000, completionRate 0.8–1. Las fechas de misión no pueden ser futuras respecto al día local del cierre.

## Reconciliación (T14 → T03)

Extremo requerido para recuperar cierres cuyo evento aún no llegó:

`GET /internal/training/quests/{questId}/settlement`, X-Service-Token igual al secreto de servicios.

```json
{
  "userId":"550e8400-e29b-41d4-a716-446655440000",
  "questId":"41afce64-b321-42bf-9100-292dc58653ab",
  "status":"COMPLETED",
  "closureFinal":true,
  "completion":{"eventId":"UUID-original","eventType":"training.completed","version":1,"occurredAt":"instante-original-UTC","source":"training-service","data":{"userId":"UUID-atleta","questId":"UUID-misión","revision":1,"scheduledDate":"YYYY-MM-DD","completedAt":"instante-original-UTC","baseXp":1000,"completionRate":1,"exercises":[{"name":"Sentadilla","sets":3,"reps":10,"weightKg":20,"targetSets":3}]}}
}
```

COMPLETED debe devolver el evento original completo y estable. T14 lo procesa mediante la misma inbox. CANCELLED/FAILED solo liberan con closureFinal=true, lo que T03 debe garantizar como resultado terminal incompatible con un commit posterior del intento autorizado. PENDING, resultado incierto o indisponibilidad conservan la autorización. T14 no expira reservas a ciegas por temporizador.

## Proyecciones e incumplimiento (T15 → T14)

progress.missed incluye userId y scheduledDate pasado en America/Guayaquil. T15 excluye descansos, cancelaciones y pausas y emite una vez por atleta/día; T14 protege además esa misma clave de negocio aunque cambie eventId.

progress.compliance incluye userId, revision creciente por atleta y compliance con las ocho claves del resumen público. Revisiones antiguas se reconocen sin sobrescribir. Ante un salto, T14 consulta:

`GET /internal/progress/compliance/{userId}`, con X-Service-Token.

200: `{"userId":"UUID","revision":5,"compliance":{"currentDays":0,"bestDays":0,"currentWeeks":0,"bestWeeks":0,"completedDaysThisWeek":0,"plannedDaysThisWeek":0,"pausedSessionsThisWeek":0,"rescheduledSessionsThisWeek":0}}`.

La instantánea debe ser al menos tan reciente como el evento recibido. Si falta, T14 reintenta y después aísla la entrega; no sobrescribe con una revisión incompleta.

## Publicación y operación (T05/T17)

T14 consume con inbox y publica con outbox atómica. Cola propia gamification-service.events; reintentos privados y cola gamification-service.failed. Acuse después del commit; tres reintentos transitorios antes de fallidos. Un replay autorizado debe conservar el cuerpo y eventId originales y dirigirse a la cola de trabajo de este consumidor, evitando volver a emitir a todos los dominios. Corregir primero la causa de un mensaje incompatible; un eventId no puede representar otro contenido.

player.level-up lleva userId, questId y level. player.record lleva userId, questId, exercise normalizado y volume. Se emite por ejercicio mejorado, pero el contador/bonificación del jugador sigue siendo una vez por misión. Los UUID de salida son estables por usuario/nivel y misión/ejercicio. T16/T17 deduplican por consumidor/eventId y proporcionan su cola/binding durable. Sin binding, T14 conserva la outbox pendiente.

T13 user.registered inicializa un perfil una sola vez. La migración histórica de T14 conserva perfiles existentes y marcas de recompensas/días revisados; T15 debe migrar las marcas equivalentes. No usar el evento de registro para reiniciar un jugador migrado.

La implementación de #15 y sus criterios diarios/semanales se detallan en [PROGRESS.md](PROGRESS.md). La validación conjunta usa T14/T15 reales; las lecturas de T03 todavía se simulan.
