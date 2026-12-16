# Notificaciones | T03, T05, T14, T15, T16, T17 y T22

T16 implementa notification-service (Node/Express/PostgreSQL, 8086). Mantiene los campos legacy de la bandeja y añade preferencias, contador y recordatorios persistentes. Gateway, T13, T14 y T15 se prueban como procesos reales. La lectura de T03 se simula hasta que su servicio implemente la instantánea ya definida en [PROGRESS.md](PROGRESS.md).

## Contrato móvil T22

Todas las rutas requieren un único Bearer. El dueño procede de T13, nunca de userId/ownerId o X-User-Id recibidos del cliente.

| Método y ruta | Respuesta |
|---|---|
| GET /api/notifications | 200 lista de últimos 100 avisos |
| GET /api/notifications/unread-count | 200 {unreadCount: número} |
| PUT /api/notifications/{id}/read | 204 vacío, idempotente; ajeno/ausente 404 |
| GET /api/notifications/preferences | 200 preferencias |
| PUT /api/notifications/preferences | 200 preferencias completas validadas |

Cada aviso contiene id, ownerId, message, createdAt, read; añade type, questId y readAt. Tipos: LEGACY, MISSION, LEVEL, RECORD, STAGNATION y REMINDER. IDs son cadenas opacas: conservarlos al marcar como leído. El orden es por fecha descendente con desempate por id. Un createdAt histórico desconocido es null y se muestra al final. El contador representa toda la bandeja, no solo la página de 100.

Preferencias:

```json
{"missionAlerts":true,"recordAlerts":true,"levelAlerts":true,"stagnationAlerts":true,"remindersEnabled":true,"reminderTime":"08:00","timeZone":"America/Guayaquil"}
```

PUT reemplaza el conjunto completo de indicadores y hora. timeZone es fijo y puede omitirse del cuerpo. No aceptar claves arbitrarias. Recordatorios corresponden a la bandeja de la sesión activa, a una hora diaria preferida; el modelo actual no incluye hora de inicio de entrenamiento. T22 integra estas rutas sin necesitar la clave interna de servicios.

## Eventos T05/T14/T15/T17

Sobre v1 existente, mensajes persistentes, exchange durable topic levelandlift.events en vhost levelandlift; cola durable independiente notification-service.events.

| Entrada | Efecto |
|---|---|
| training.scheduled | Proyectar y programar si activa |
| training.rescheduled | Cancelar pendiente anterior y programar nueva fecha |
| training.cancelled / training.paused | Cancelar pendientes |
| training.resumed | Reprogramar si activa y aún no entregada ese día |
| training.completed | Cancelar pendiente y crear aviso de misión |
| player.level-up | Crear aviso por usuario/nivel |
| player.record | Crear aviso por misión/ejercicio normalizado |
| progress.stagnated | Crear aviso por ejercicio/semana de evaluación |

T03 debe mantener revision creciente por sesión y propiedad estable. Se conservan eventId y occurredAt en reenvíos. T14/T15 mantienen sus IDs estables de salida. Inbox y efectos de negocio se confirman con el mensaje/proyección en la misma transacción. Cambiar eventId no elude las claves de negocio. Preferencias desactivadas dejan una marca de procesamiento, sin publicación retroactiva al reactivar.

Reintentos privados 1/5/15 segundos y notification-service.failed para incompatibles, conflictos o agotados. El envío a retry/fallidos exige confirmación y enrutamiento antes del acuse original. T17 puede reprocesar la entrega original preservando cuerpo/eventId y dirigiéndola solo al consumidor afectado.

## Confirmación de recordatorios con T03

T16 consulta GET /internal/training/quests/{questId}/projection con X-Service-Token configurado como el secreto compartido GAMIFICATION_INTERNAL_TOKEN/NOTIFICATION_INTERNAL_TOKEN. Debe devolver userId, questId, revision, scheduledDate, status y title, compatible con la instantánea completa que usa T15. No sirve una proyección secundaria atrasada.

Solo PENDING/IN_PROGRESS/PARTIAL son activas. Una revisión insuficiente, propietario distinto o dependencia caída mantiene el trabajo diferido. El estado/date confirmado y las preferencias se comprueban antes de insertar el aviso. No se envían recordatorios de días anteriores; los pendientes se recuperan solo durante el mismo día de negocio en America/Guayaquil.

Las cancelaciones se serializan con la entrega local y afectan a trabajos PENDING; un aviso ya entregado conserva el historial. La clave sesión/día evita repetirlo tras una reanudación o un cambio de preferencias ese mismo día. Un cambio en T03 posterior a la decisión de entrega no es un trabajo pendiente que pueda cancelarse retroactivamente.

## Corte histórico

T16 importa la bandeja y proyecciones de sesiones desde un snapshot de solo lectura, conserva IDs/texto/lecturas/fechas y exige un instante de corte explícito. Se suprimen avisos de eventos originales anteriores o iguales al corte, porque la tabla legacy carece de metadatos para reconstruir questId/tipo. No regenerar occurredAt al reproducir historia. Los eventos nuevos calculados tras el corte siguen el flujo normal. Ensayar con datos restaurados y mantener un único escritor durante la transición.

La ejecución usa solo NOTIFICATION_DATABASE_URL y no aplica DDL. El propietario de migraciones se configura desde el anfitrión con NOTIFICATION_MIGRATION_DATABASE_URL; nunca se transmite por Compose. El modo legacy del Gateway permanece hasta el corte conjunto.
