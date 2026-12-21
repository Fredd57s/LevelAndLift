# Eventos de dominio | #5 y #17

Usar el exchange durable de tipo topic `levelandlift.events` en el vhost `levelandlift`. La clave de enrutamiento coincide con eventType. Cada consumidor tiene una cola durable independiente, por ejemplo `progress-service.events` y `gamification-service.events`, con enlaces a las claves que necesita. Enviar JSON UTF-8 con entrega persistente.

## Ejemplo para probar productores y consumidores

```json
{
  "eventId":"a5ec3e26-10ab-40cd-a304-197632661742",
  "eventType":"training.completed",
  "version":1,
  "occurredAt":"2027-01-04T20:30:00Z",
  "source":"training-service",
  "data":{
    "userId":"550e8400-e29b-41d4-a716-446655440000",
    "questId":"41afce64-b321-42bf-9100-292dc58653ab",
    "revision":2,
    "scheduledDate":"2027-01-04",
    "completedAt":"2027-01-04T20:30:00Z",
    "baseXp":1000,
    "completionRate":1.0,
    "exercises":[{"name":"Sentadilla","sets":3,"reps":10,"weightKg":20}]
  }
}
```

La versión describe el formato del mensaje. La revisión aumenta por sesión y permite descartar actualizaciones antiguas. Conservar eventId al reenviar. Todos los mensajes incluyen data.userId. Usar UUID para los identificadores nuevos, fechas locales para los días e instantes UTC para la auditoría. Excluir tokens, contraseñas y conversaciones.

La versión 1 permite agregar campos opcionales. Un cambio que elimine campos, cambie sus tipos o altere su significado requiere una nueva versión y coordinación con los consumidores antes de publicar. Cada tipo conserva el productor de la tabla. El sobre queda inmutable desde que se escribe en la outbox. En reintentos y reenvíos se conservan el cuerpo, eventId y occurredAt. El transporte usa el mismo eventId en messageId y el mismo eventType en type y routing key.

## Matriz de entrega v1

| Clave | Productor | Consumidores | Datos adicionales mínimos |
|---|---|---|---|
| user.registered | auth-service | Gamificación | El userId basta para inicializar el jugador |
| training.scheduled | training-service | Progreso, Notificaciones | questId, revision, scheduledDate, status, title |
| training.rescheduled | training-service | Progreso, Notificaciones | questId, revision, originalScheduledDate, scheduledDate, status, title |
| training.cancelled | training-service | Progreso, Notificaciones | questId, revision, scheduledDate |
| training.paused | training-service | Gamificación, Progreso, Notificaciones | pauseId, start, end, reason, sessions |
| training.resumed | training-service | Gamificación, Progreso, Notificaciones | pauseId, resumedOn, sessions |
| training.completed | training-service | Gamificación, Progreso, Notificaciones | Campos del ejemplo, con resultados realizados |
| progress.missed | progress-service | Gamificación | scheduledDate, una vez por atleta y día incumplido |
| progress.compliance | progress-service | Gamificación | revision por usuario y objeto compliance del resumen |
| progress.stagnated | progress-service | Notificaciones | exercise, weekStart |
| player.level-up | gamification-service | Notificaciones | level, questId |
| player.record | gamification-service | Notificaciones | questId, exercise |

Emitir un evento por sesión creada, incluso al copiar semanas. En pausas y reanudaciones, sessions contiene questId, revision, scheduledDate y status por sesión afectada. El fin de pausa puede ser null. Las sesiones nuevas que caen dentro de una pausa se publican con estado PAUSED. Mantener el día de negocio en America/Guayaquil.

## Entrega y consistencia

1. El productor confirma el cambio y una fila outbox en la misma transacción local. El publicador reintenta los pendientes y marca el envío tras confirmación del broker y enrutamiento válido.
2. El consumidor valida la versión y guarda el cambio y el par único consumidor/eventId en la misma transacción. Confirma la entrega después del commit. Ante duplicados ya confirmados responde con acuse sin repetir el efecto.
3. Para fallos transitorios, reintentar con espera creciente hasta tres veces. Derivar mensajes incompatibles o agotados a una cola de fallidos por consumidor. Registrar eventId y motivo para permitir reprocesamiento.
4. Proteger además las claves de negocio: una recompensa por questId, una penalización por usuario y día, un logro por usuario y tipo. Detectar saltos de revisión y reconciliar con el propietario antes de sobrescribir una proyección.

## Publicación de Entrenamientos (#5)

Entrenamientos escribe el JSON en training_outbox al confirmar su transacción. El publicador envía esa fila a RabbitMQ con entrega persistente, mandatory y confirmación del broker. Un retorno por falta de ruta, una confirmación negativa o un fallo de conexión conserva la fila pendiente. La espera entre intentos crece hasta cinco minutos. Ese reintento de publicación sigue activo hasta que haya confirmación. Las tres esperas del #17 corresponden al procesamiento de una entrega ya recibida por el consumidor.

Compose declara las colas y enlaces con event-topology antes de arrancar los perfiles con servicios. El broker puede caer después del arranque y la API de Entrenamientos sigue guardando las operaciones que solo necesitan su base y dependencias HTTP. Al recuperar RabbitMQ, el publicador retoma las filas pendientes. Si el broker confirmó pero se perdió el commit de published_at, el mismo evento puede volver a entregarse. Los consumidores deduplican con sus inbox y claves de negocio.

## Cierre de misión y salud

Para #3 y #14, acordar una autorización idempotente de Gamificación por usuario y questId antes del cierre. Validar HP y reservar la decisión. Si Gamificación está indisponible, devolver 503 antes de confirmar la misión. Entrenamientos verifica titularidad, estado y cumplimiento al confirmar. Si falla, liberar la autorización. Si se confirma, el evento liquida la recompensa una sola vez. Reconciliar autorizaciones pendientes consultando el estado de la misión antes de liberarlas. La interfaz puede mostrar la recompensa pendiente.

## Pruebas entre equipos

Freddy publica el ejemplo dos veces. Edith verifica una única recompensa y un aviso de cierre. Repetir con el consumidor detenido y reiniciarlo. Interrumpir el broker durante una escritura y comprobar que la fila pendiente sale al recuperarse. Verificar que una entrega inválida queda aislada y la siguiente válida avanza.

## Implementación y coordinación de #14

Ver el [contrato de Gamificación](GAMIFICATION.md) para las reservas PUT/DELETE, elegibilidad de récords en cierres parciales, consultas de reconciliación pendientes de integrar con T03/T15 y operación de reintentos/fallidos. El productor de T14 usa outbox e IDs estables; los consumidores deben deduplicar.

## Implementación y coordinación de #15

Ver el [contrato de Progreso](PROGRESS.md) para proyecciones, revisión diaria confirmada por T03, semanas comparables y métricas sin carga adicional. T15 implementa la lectura interna de cumplimiento que usa T14 y publica mediante outbox con IDs estables.

## Implementación y coordinación de #16

El [contrato de Notificaciones](NOTIFICATIONS.md) define las claves de bandeja, preferencias, recordatorios y cancelaciones, junto con la entrega durable de reintentos/fallidos. T16 consume las salidas de T14/T15 y mantiene la interfaz para T22.

## Integración de #17

La [topología y guía de operación](../../backend/infrastructure/rabbitmq/README.md) centraliza rutas/versiones y documenta diagnósticos, reintentos, inspección y replay dirigido. Los tres consumidores utilizan recursos locales generados desde topology.json y ejecutan el mismo corpus de validación. Se conservan las colas existentes y las claves de inbox/negocio; el acuse sucede tras commit o transferencia confirmada.

T19 utiliza los eventos existentes de pausa/reanudación para verificar el regreso deportivo. Las reglas y el tratamiento de eventos desordenados están en [ACHIEVEMENTS.md](ACHIEVEMENTS.md). No se añade un evento de desbloqueo ni una recompensa extra en esta issue.

T20 añade `exercises` (snapshot con catalogId cuando existe, resultados y targetSets) a scheduled/rescheduled/cancelled de T03. Es un campo adicional del sobre v1 existente para conservar la pertenencia del ejercicio antes del cierre. No añade tipos, bindings ni destinatarios.
