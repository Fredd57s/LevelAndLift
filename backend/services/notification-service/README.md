# Notificaciones — issue #16

Servicio Node.js 24 / Express, puerto interno 8086, base propia level_notifications. El núcleo usa puertos estructurales documentados con JSDoc y no importa Express, pg ni amqplib. HTTP, PostgreSQL, autenticación remota, mensajería y procesos de fondo son adaptadores. La entrega de esta issue es la bandeja persistida; T22 integra estas rutas en Flutter.

## Bandeja y contrato T22

| Método | Ruta | Resultado |
|---|---|---|
| GET | /api/notifications | 200: últimos 100 avisos del usuario |
| GET | /api/notifications/unread-count | 200: {unreadCount: número} |
| PUT | /api/notifications/{id}/read | 204 vacío; 404 ausente o ajeno |
| GET | /api/notifications/preferences | 200: preferencias del usuario |
| PUT | /api/notifications/preferences | 200: reemplazo completo validado |
| GET | /health | 200 listo; 503 base/esquema inaccesible |

La lista conserva id, ownerId, message, createdAt y read, ordenando createdAt DESC e id DESC para desempatar; timestamps históricos desconocidos van al final. Añade type, questId y readAt. El conteo incluye todos los no leídos, aunque no quepan en los últimos 100. El marcado es idempotente y conserva la primera readAt conocida.

Cada petición valida un único Bearer directamente con T13, también si el Gateway ya lo validó. No usa X-User-Id, userId/ownerId de consulta o el cuerpo para resolver identidad. Sesiones revocadas/vencidas dan 401; T13 indisponible, 503; avisos ajenos, 404. Las nuevas rutas exactas de conteo y preferencias están agregadas al Gateway y a sus pruebas. El modo de enrutamiento actual permanece igual.

Preferencias por defecto y cuerpo completo de PUT:

```json
{"missionAlerts":true,"recordAlerts":true,"levelAlerts":true,"stagnationAlerts":true,"remindersEnabled":true,"reminderTime":"08:00","timeZone":"America/Guayaquil"}
```

Aceptar hora HH:mm de 00:00 a 23:59. timeZone puede omitirse en PUT y siempre se devuelve America/Guayaquil. Se rechazan zonas arbitrarias, claves desconocidas, booleanos simulados y cuerpos incompletos. Cambiar preferencias afecta los avisos futuros; los eventos omitidos por opt-out se registran como procesados para que un replay no los entregue al reactivar la opción.

## Eventos y duplicados

Cola durable propia notification-service.events, exchange topic durable levelandlift.events, vhost levelandlift. Consume:

- training.scheduled/rescheduled/cancelled/paused/resumed/completed: proyección de sesión y ciclo del recordatorio; completed genera aviso de misión.
- player.level-up y player.record de T14: avisos de nivel y récord.
- progress.stagnated de T15: aviso por ejercicio y semana.

Conserva el sobre v1 de EVENTS.md y valida productor, tipo, identificadores e instantes. La transacción guarda proyección, cancelación/programación de trabajos, efecto de negocio, mensaje e inbox antes del acuse. Hay claves únicas por consumidor/eventId y, además, por misión, nivel del usuario, misión/ejercicio, ejercicio/semana o sesión/día. Cambiar eventId no repite un aviso ya aplicado; contenido contradictorio para la misma identidad se aísla.

Cada escritura se serializa con el bloqueo de la fila del usuario; las restricciones de PostgreSQL protegen además carreras de distintos consumidores. La entrega a la bandeja es la inserción local de ese mismo commit: no requiere una publicación externa posterior. Las filas de recordatorios y de efectos son durables, no temporizadores en memoria.

Revisiones antiguas se reconocen sin revertir estado. Un salto consulta la instantánea canónica de T03 en GET /internal/training/quests/{questId}/projection. Esa ruta ya está definida en el contrato de Progreso, pero el servicio de T03 aún no está disponible en esta rama. El cliente de T16 la usa con X-Service-Token y rechaza respuestas de otro usuario o insuficientes.

Errores incompatibles/conflictos pasan a notification-service.failed. Los transitorios tienen tres reintentos durables privados, tras 1, 5 y 15 segundos. El reenvío persistente a retry/fallidos usa mandatory y publisher confirms antes de acusar el original. Si el reenvío falla, se conserva el original sin acuse. Los reintentos no se difunden de nuevo al resto de consumidores. Fallidos conserva cuerpo original, eventId y motivo; los logs operativos no imprimen cuerpos, credenciales ni tokens. Reprocesar con el cuerpo/eventId originales, corrigiendo primero la dependencia o el productor.

## Recordatorios

Las sesiones actuales tienen fecha, pero no hora de inicio. Se programa un recordatorio de bandeja a la hora preferida de esa fecha local; por defecto 08:00 America/Guayaquil. No se inventa un inicio de sesión para calcular minutos de anticipación. Solo PENDING, IN_PROGRESS y PARTIAL son activas; FAILED, COMPLETED, CANCELLED y PAUSED no generan pendientes.

Un trabajador recupera trabajos vencidos cada segundo. Puede recuperar un recordatorio tras reinicio durante el mismo día; al cambiar de día expira los pendientes antiguos sin publicarlos. Antes de entregarlo exige una instantánea actual de T03: si el servicio está caído o atrasado, espera y reintenta con backoff hasta 300 segundos. La entrega valida estado, fecha y preferencias nuevamente bajo el mismo bloqueo que las cancelaciones.

Completar, cancelar, reprogramar o pausar cancela los trabajos PENDING de esa misión. Una reprogramación crea el de la nueva fecha; una reanudación puede reactivar el del día si aún no se había enviado. Apagar recordatorios cancela todos los pendientes del usuario; cambiar hora actualiza su programación. SENT nunca se reactiva ese día. La unicidad de mensaje y trabajo impide duplicados si dos trabajadores coinciden.

Los avisos ya entregados permanecen como historial de la bandeja. La confirmación previa de T03 protege frente a eventos atrasados, pero una modificación confirmada después de la decisión de entrega no convierte ese aviso histórico en un trabajo pendiente. Se cancela el trabajo local antes de confirmar el procesamiento de cada evento de cambio.

## Persistencia y despliegue

NOTIFICATION_DATABASE_URL es la URI PostgreSQL del rol de ejecución (TLS para Neon). También se utilizan AUTH_URL, TRAINING_URL, NOTIFICATION_INTERNAL_TOKEN y RABBITMQ_*. La clave interna puede tomar GAMIFICATION_INTERNAL_TOKEN como fallback; Compose pasa ese secreto compartido como NOTIFICATION_INTERNAL_TOKEN, compatible con T14/T15/T03. No enviarlo a Flutter.

V001 crea notification_users, notification_messages, notification_sessions, notification_inbox, notification_effects y notification_reminders. V002 agrega auditoría de importaciones. Las migraciones tienen checksums normalizados entre CRLF/LF, bloqueo de ejecución y transacción atómica; rechazan cambios en versiones aplicadas. El servidor nunca aplica DDL al arrancar.

```powershell
cd backend/services/notification-service
npm ci
# Configurar variables del proceso. .env no se carga automáticamente.
npm run migrate
npm start
```

El CLI utiliza NOTIFICATION_MIGRATION_DATABASE_URL si está configurada; en otro caso usa la conexión de ejecución. La cuenta propietaria solo se configura en el anfitrión, nunca se transmite por Compose. Apuntar únicamente a level_notifications, no al monolito ni a otra base de dominio.

Docker usa npm ci con package-lock.json, ejecuta con UID 10001 y comprueba salud con Node. Desde la raíz, tras aplicar las migraciones de cada servicio:

```powershell
docker compose --profile auth --profile gamification --profile progress --profile notification up -d --build --wait
```

Mantener ROUTING_MODE=legacy hasta el corte coordinado. No se cambian las URLs de Flutter. NOTIFICATION_MESSAGING_ENABLED y NOTIFICATION_REMINDERS_ENABLED son true por defecto y permiten ensayos aislados sin consumidores o sin el trabajador de recordatorios.

## Migración histórica

Ensayar en una copia restaurada, detener escritores antiguos durante el corte y aplicar primero el esquema destino. Configurar LEGACY_DATABASE_URL de un rol de solo lectura sobre players, inbox_messages y routine_quests. Registrar explícitamente NOTIFICATION_IMPORT_CUTOFF como instante UTC del corte acordado:

```powershell
$env:NOTIFICATION_IMPORT_CUTOFF = '2026-12-16T18:00:00Z' # Sustituir por el corte real.
npm run import:legacy
```

El importador usa un snapshot REPEATABLE READ READ ONLY y una única transacción destino. Conserva IDs opacos de avisos, ownerId textual, texto exacto, estado leído y createdAt con su precisión PostgreSQL, incluidos timestamps desconocidos. Las proyecciones de sesión se copian con revisión 0 para programar recordatorios de sesiones activas actuales/futuras. No entrega mensajes durante el CLI.

El texto legacy no contiene questId/tipo suficiente para reconstruir claves de evento. Por eso se conserva una marca explícita de corte por usuario: los eventos históricos con occurredAt ≤ corte se proyectan/deduplican, pero no generan otro aviso de misión, nivel, récord o estancamiento. Los productores/replays deben conservar el instante original. Los avisos nuevos calculados después del corte se tratan como eventos nuevos; no se intenta interpretar texto antiguo para inventar identidades de dominio.

Repetir la misma copia y el mismo corte conserva datos y no duplica avisos. Un conflicto, propietario ausente o fila inválida revierte todo junto con la auditoría. No se usa como sincronizador sobre tráfico abierto. Coordinar con T03/T14/T15 las marcas de eventos históricos y comparar conteos/lecturas antes de abrir tráfico real.

## Verificación reproducible

```powershell
npm test
.\scripts\verify.ps1
```

El script necesita Node 24, Python 3.13, JDK 21/Maven y Docker Desktop Linux. Crea credenciales efímeras, un PostgreSQL con cuatro bases independientes y RabbitMQ propios. Ejecuta pruebas de Node, regresiones de T13/T14/T15/Gateway y una integración con esos servicios reales. Solo el extremo de instantánea/días de T03 se simula porque su microservicio aún está ausente.

Cubre propiedad, conteos >100, preferencias, reintentos concurrentes, lectura idempotente, cancelación/reprogramación, entrega automática y conciliada, productores reales de misión/nivel/récord/estancamiento, mensajes inválidos/fallidos, rollback, reinicio del consumidor y broker, migración/actualización de esquema y caída de PostgreSQL. Construye/arranca la imagen y prueba una escritura con rol PostgreSQL DML y usuario Linux sin root. No usa .env, Neon ni bases privadas; limpia solo sus recursos con etiqueta única. Admite -MavenCommand, -PythonCommand y -SkipImage. Si la red local usa raíces de confianza del sistema, Node 24 permite NODE_USE_SYSTEM_CA=1; no se desactiva TLS.

## Integración de eventos #17

La topología/versiones se leen del recurso generado desde [el contrato común y su guía de operación](../../infrastructure/rabbitmq/README.md). La verificación conjunta de reinicio tras commit sin ack, fallidos observables y replay dirigido se ejecuta desde `backend/infrastructure/rabbitmq/scripts/verify.ps1`. Las cabeceras antiguas de reintento se conservan junto con el diagnóstico uniforme de #17.
