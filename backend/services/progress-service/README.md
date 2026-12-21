# Progreso y estadísticas — issue #15

Servicio independiente Python 3.13 / FastAPI, puerto interno 8084, propietario de level_progress. El núcleo contiene reglas y casos de uso sin FastAPI, PostgreSQL, HTTPX o Pika. Los puertos definen repositorio/unidad de trabajo, reloj, identidad, Entrenamientos y sugerencias; los adaptadores conectan PostgreSQL, RabbitMQ y HTTP. Mantiene el modo de enrutamiento actual y el backend legacy.

## Reglas y referencias

El cálculo de cumplimiento es una traducción de ComplianceStreak.calculate del backend Java:

- Cuenta días con sesiones previstas, no días consecutivos de calendario. Descansos, PAUSED y CANCELLED son neutros; también semanas sin sesiones activas.
- Un día se cumple cuando todas sus sesiones activas están COMPLETED a tiempo. El día actual pendiente no rompe la racha; un día pasado incumplido sí. Dos sesiones del mismo día cuentan como un día.
- Las semanas comienzan el lunes. Una semana actual con sesiones futuras/pendientes conserva la racha semanal previa y se incorpora cuando termina todo lo previsto. No se da por completa de manera anticipada.
- scheduledDate y fechas de negocio son YYYY-MM-DD en America/Guayaquil. completedAt y occurredAt deben incluir zona y se convierten a UTC para auditoría; la puntualidad se decide por el día local de completedAt. La zona de negocio es fija, no depende del huso horario del contenedor.
- Se conservan los mejores valores conocidos y la racha conocida del origen como mínimo de bestDays al migrar.

Para estancamiento se comparan las tres semanas de calendario anteriores, excluyendo la actual. Se agregan solo resultados de ejercicios cumplidos, normalizando nombre con trim/minúsculas. Ambas variaciones semanales deben ser ≤2 %; las disminuciones también activan el criterio, como en StagnationDetector. No se compara una semana ausente, sin volumen positivo o con sesiones activas incompletas/tardías. Esta última protección amplía el detector legacy, que solo agregaba las ejecuciones completadas.

Con carga positiva se usa peso × series × repeticiones (VOLUME). Sin carga adicional se usa series × repeticiones (REPETITIONS), sin inventar el peso corporal. No se mezclan unidades de ejercicios con/sin carga entre semanas ni dentro de una semana. exerciseMetrics expone unidad y valores para IA; stagnatedExercises conserva la lista de nombres que consume Flutter.

Las alertas progress.stagnated se publican solo después de confirmar los 21 días de referencia con T03 o disponer de sus marcas históricas migradas; el resumen puede mostrar candidatos mientras esa confirmación está pendiente. Una alerta por usuario/ejercicio/semana de evaluación.

## HTTP

| Método | Ruta | Acceso |
|---|---|---|
| GET | /api/progression/analytics | Bearer; rango, ejercicio y comparativas T20 |
| GET | /api/progression | Bearer validado en T13; resumen Flutter |
| GET | /internal/progress/compliance/{userId} | X-Service-Token; contrato real que consulta T14 |
| GET | /internal/progress/metrics/{userId} | X-Service-Token; métricas para IA, sin pedir sugerencias |
| GET | /health | 200 esquema accesible; 503 indisponible |

El resumen público conserva today, timeZone, compliance (ocho contadores), stagnatedExercises, pauses, suggestions y aiAvailable. Añade userId, revision, exerciseMetrics y recentSessions. La identidad sale de T13 en cada petición, nunca de X-User-Id o de userId recibido por consulta. Sesión inválida/revocada: 401; dependencia o base caída: 503; datos inválidos: 400; contrato en conflicto: 409. Las rutas internas no se agregan al Gateway público.

El secreto interno es PROGRESS_INTERNAL_TOKEN, con fallback a GAMIFICATION_INTERNAL_TOKEN para compatibilidad con T14. Compose transmite solo este último como clave del servicio. T03/T04 deben recibir el secreto mediante configuración privada, nunca Flutter. Sin secreto, las operaciones internas devuelven 503; una clave incorrecta devuelve 403.

Progreso consulta a IA por GET /internal/ai/suggestions/{userId}. Si falla, devuelve aiAvailable=false y la última lista válida persistida, o []. La lectura de IA hacia Progreso utiliza metrics y no consulta nuevamente IA, evitando recursión. El extremo de IA queda pendiente de integrar con T04.

## Proyecciones, eventos y consistencia

Consume training.scheduled, training.rescheduled, training.cancelled, training.paused, training.resumed y training.completed del sobre v1 existente. Guarda proyección, inbox y outbox en una misma transacción; el acuse sucede después del commit. Cada escritura bloquea la fila del usuario. Las restricciones de inbox y revisiones evitan efectos repetidos, también cuando cambia eventId. Un mismo eventId/revisión con contenido distinto da conflicto.

Una revisión antigua se reconoce sin sobrescribir. Los saltos requieren GET /internal/training/quests/{questId}/projection y una instantánea canónica de revisión suficiente. No se inventan revisiones, datos ausentes ni el origen de una pausa. Una reanudación recibida antes del evento de pausa se reintenta; si agota el presupuesto queda en fallidos para replay. Los lotes de pausa/reanudación son atómicos por evento.

Cola propia durable progress-service.events, exchange topic durable levelandlift.events en vhost levelandlift. Tres reintentos transitorios privados de 1, 5 y 15 segundos; errores incompatibles/conflictos o intentos agotados van a progress-service.failed con el cuerpo original, eventId y motivo. El reenvío persistente a reintento/fallidos exige confirmación y enrutamiento antes del acuse original. Los reintentos no se vuelven a difundir a los demás consumidores.

Publica con outbox y UUID estables:

- progress.compliance: userId, revision y compliance completo; T14 mantiene la copia del perfil.
- progress.missed: userId y scheduledDate, una vez por usuario/día; T14 protege además esa clave de negocio.
- progress.stagnated: userId, exercise, weekStart, metric y weeks; T16/T17 proporcionan su cola/binding y deduplicación.

La outbox usa FOR UPDATE SKIP LOCKED, mensajes persistentes, mandatory y publisher confirms. No marca envío sin confirmación/enrutamiento. Reintenta con espera creciente hasta 300 segundos. Una caída del broker permite guardar proyecciones/lecturas locales y conserva los eventos pendientes. /health mide el esquema PostgreSQL; los fallos de mensajería se observan mediante logs y tablas pendientes. No se imprimen cuerpos, URLs con contraseña, tokens o conversaciones.

## Revisión diaria y confirmación de T03

Un trabajador cada 60 segundos recupera los días pendientes al arrancar y después de caídas. Revisa días anteriores a hoy, desde las 00:10 locales para el día recién cerrado. La gracia también se respeta al comenzar una semana nueva. Los resúmenes de lectura actualizan el cumplimiento, pero nunca emiten una penalización sin confirmar el día.

Antes de clasificar un día, consulta GET /internal/training/users/{userId}/days/{date}. T03 debe devolver todas sus sesiones, incluidas pausadas/canceladas, con resultados canónicos y finalized=true. Los descansos devuelven sessions=[]. finalized representa un cierre consistente del día para la evaluación: T03 debe hacer visibles todos los commits aplicables y no permitir cambios retroactivos que invaliden una penalización ya confirmada sin acordar compensaciones. Un estado pendiente, respuesta vieja o servicio caído conserva la evaluación pendiente; no se descuenta HP por una proyección posiblemente atrasada.

Se reconciliará una misión que se haya movido fuera del día antes de clasificarlo como descanso. Días con cero sesiones activas son neutros. Si una o más sesiones activas no se cumplieron a tiempo, se publica un único incumplimiento. Se guardan también las revisiones neutras y las marcas migradas para evitar reevaluar el pasado.

Los extremos de consulta de T03 siguen pendientes de incorporar en su servicio, que aún no está disponible en esta rama. Están implementados los clientes/puertos de T15 y probados con simuladores. Ver [el contrato de coordinación](../../../docs/contracts/PROGRESS.md).

## Configuración y migraciones

Ejecución: PROGRESS_DATABASE_URL (URI PostgreSQL con credenciales del rol restringido y TLS en Neon), AUTH_URL, TRAINING_URL, AI_URL, PROGRESS_INTERNAL_TOKEN y RABBITMQ_*. Interruptores: PROGRESS_MESSAGING_ENABLED y PROGRESS_DAILY_ENABLED (true por defecto). Compose fija PROGRESS_RUN_MIGRATIONS=false.

Migraciones propias con checksum, bloqueo de migración PostgreSQL y transacción atómica:

- V001: usuarios/proyecciones, pausas, inbox, días revisados, alertas y outbox.
- V002: auditoría de importación.
- V003: fecha real de ejecución e índice para estadísticas por periodo.

Los checksums normalizan CRLF/LF. No hay baseline implícito, limpieza ni DDL en ejecución normal. La conexión propietaria PROGRESS_MIGRATION_DATABASE_URL solo se usa desde el anfitrión; no se entrega al contenedor. Si se omite, el CLI utiliza PROGRESS_DATABASE_URL.

```powershell
cd backend/services/progress-service
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m progress migrate
.\.venv\Scripts\python.exe -m uvicorn progress.app:create_app --factory --host 127.0.0.1 --port 8084
```

Apuntar solo a level_progress, nunca al monolito u otra base de dominio. Configurar variables en el proceso; el servicio no carga .env automáticamente. La imagen Docker ejecuta con UID 10001 y usa Python para su healthcheck; no necesita curl. Para iniciar los servicios construidos desde la raíz, tras aplicar sus migraciones:

```powershell
docker compose --profile auth --profile gamification --profile progress up -d --build --wait
```

Mantener ROUTING_MODE=legacy hasta el corte coordinado de todos los dominios. No se cambian las URLs de Flutter ni se migra una base real al ejecutar las pruebas.

## Importar historia legacy

Respaldar/restaurar una copia aislada, detener escritores durante el corte y migrar primero el destino. Configurar LEGACY_DATABASE_URL para un rol de solo lectura sobre players, routine_quests, quest_exercises y training_pauses:

```powershell
python -m progress import-legacy
```

Lee un snapshot REPEATABLE READ de solo lectura. Copia IDs literalmente (también su forma textual), fechas conocidas/desconocidas, estados, resultados de ejercicios, pausas y racha conocida. Importa inactivity_reviewed por usuario/día como MIGRATED para no volver a penalizar días ya revisados por el monolito/T14. Las sesiones históricas comienzan con revisión local 0; el primer evento nuevo usa revisión ≥1.

No publica alertas ni penalizaciones históricas durante la importación. Los resúmenes se reconstruyen al leer/revisar y pueden publicar la proyección de cumplimiento para T14. Un conflicto o fila inválida revierte todo el destino y la auditoría; el origen no se modifica. Repetir una copia idéntica antes de abrir tráfico no duplica sesiones, pausas ni marcas. No es un sincronizador de deltas sobre tráfico abierto. Comparar conteos, referencias y totales con T03/T14 antes del corte.

## Pruebas

```powershell
python -m unittest discover -s tests -p 'test_*.py' -v
.\scripts\verify.ps1
```

El verificador necesita Python 3.13, JDK 21/Maven y Docker Desktop Linux. Crea un venv y recursos PostgreSQL/RabbitMQ desechables con etiquetas únicas y credenciales efímeras. Usa tres bases separadas para Progreso, T13 y T14. Ejecuta pruebas de esos módulos/Gateway, compila directamente las reglas Java originales para contrastarlas con Python y levanta T13/T14/Gateway reales. Los extremos de T03 y de sugerencias IA son simuladores de contrato. Construye/arranca la imagen con rol PostgreSQL limitado a DML y usuario Linux sin root; comprueba también el CLI migrate y Compose.

Cubre neutralidad, semanas incompletas, días/zonas, carga cero, reintentos concurrentes, saltos de revisión, rollback con fallo de outbox, replay/fallidos, caída de broker/base, compatibilidad HTTP y la recepción real de incumplimientos en T14. No lee .env ni utiliza Neon. Limpia únicamente sus recursos etiquetados; no ejecuta prune ni compose down. Admite -PythonCommand, -MavenCommand y -SkipImage.

## Integración de eventos #17

La topología/versiones se leen del recurso generado desde [el contrato común y su guía de operación](../../infrastructure/rabbitmq/README.md). La verificación conjunta de reinicio tras commit sin ack, fallidos observables y replay dirigido se ejecuta desde `backend/infrastructure/rabbitmq/scripts/verify.ps1`. Las cabeceras antiguas de reintento se conservan junto con el diagnóstico uniforme de #17.

## Estadísticas avanzadas T20

El caso de uso `AnalyticsService` consulta por dueño un único snapshot de fechas programadas/ejecutadas; no modifica proyecciones, rachas o outbox. La API `/api/progression/analytics` ofrece filtros de 1–366 días, ejercicio por catalogId o nombre histórico, agrupación semanal/mensual, historial paginado y comparación anterior. Mantiene separadas las unidades con/sin carga y distingue null de un cero registrado.

Aplicar V003 con la cuenta de migración antes de arrancar el contenedor actualizado. Reconstruir también Entrenamientos (detalle de ejercicios en eventos de planificación), Gateway y Flutter. No hay nuevos secretos o bindings. [Contrato completo](../../../docs/contracts/ADVANCED_STATISTICS.md).

Si el entorno de compilación requiere certificados públicos de su red, el verificador admite `-PipCaFile <archivo.pem>` y lo transmite como secreto BuildKit al Dockerfile existente. La verificación TLS se conserva y ese archivo no se añade a la imagen.
