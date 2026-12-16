# Planificación, constancia e IA

## Uso desde el teléfono

- Misiones → +: un día, varias fechas o repetición semanal con fecha de fin, días e intervalo. Se crean sesiones independientes y no se repite indefinidamente; el horizonte máximo es un año.
- Misiones → repetir semana: copia la semana elegida a las semanas inmediatamente siguientes. Conserva rutinas diferentes por día y evita duplicar sesiones equivalentes.
- Abre una sesión para registrar cada ejercicio. El diálogo conserva los datos si falla el envío y permite reintentar. Una respuesta 204 actualiza solo ese ejercicio; no se vuelve a consultar toda la lista.
- Editar/reprogramar: solo sesiones de hoy o futuras, sin completar. Puede aplicarse a esa sesión o a las futuras de su serie. La fecha original se conserva; mover una serie desplaza sus fechas el mismo número de días. No se reemplazan ejercicios con ejecución registrada.
- Cancelar: esa sesión o las futuras de su serie. Una cancelación no da XP ni cuenta como falta; permanece visible para auditoría.
- Progreso: racha diaria, semanal, mejores rachas, cumplimiento semanal e historial de pausas. Permite pausar desde hoy por motivo general y reanudar; no se pide información clínica.
- Progreso → sugerencias: elige una rutina o el progreso general. Las respuestas se guardan y no cambian automáticamente el plan.

## Reglas vigentes (sustituyen las reglas antiguas de racha)

Una misión requiere el 80 % de sus ejercicios; cada ejercicio cuenta al alcanzar sus series objetivo. Se conservan las reglas de XP y récords.

Un día suma cuando todas sus sesiones exigibles se completaron en la fecha programada. Un día pasado incompleto rompe la racha y puede descontar 15 HP una sola vez. Una finalización tardía conserva el entrenamiento y sus recompensas, pero no repara el cumplimiento puntual ni devuelve HP. El día actual no se declara perdido antes de que termine.

Los descansos, pausas y cancelaciones son neutrales: no suman ni rompen la racha. Una semana suma cuando se cumplieron todas sus sesiones exigibles; una semana sin compromisos conserva la racha sin sumar. La semana actual todavía incompleta no rompe el contador de semanas anteriores. Zona de negocio: America/Guayaquil.

Una pausa puede comenzar hoy y terminar en una fecha inclusiva o quedar abierta. No modifica faltas anteriores. Las sesiones creadas dentro de ella nacen pausadas. Reanudar conserva pausadas las sesiones pasadas y reactiva las de hoy y futuras, manteniendo la ejecución ya registrada. Una pausa abierta nunca se rellena con sesiones nuevas automáticamente. Reanudar el mismo día puede producir un intervalo histórico vacío (fin anterior al inicio): representa una pausa terminada sin días excluidos.

Las rachas se reconstruyen a partir del historial; no son contadores manipulables desde Flutter. Los entrenamientos antiguos sin fecha no se convierten artificialmente en días cumplidos.

## Activación y migración

Reinicia el backend y vuelve a ejecutar Flutter. La conexión de la aplicación continúa siendo Neon; no requiere PostgreSQL local ni Docker.

Flyway aplica automáticamente `src/main/resources/db/migration/postgresql/V1__planning_pauses_and_suggestions.sql` antes de JPA. Adopta el esquema existente con baseline 0 y añade tablas de planes, pausas y sugerencias, columnas de serie/fecha original y los estados PAUSED/CANCELLED. No borra filas de entrenamiento. `clean` está deshabilitado. El esquema base sigue siendo el de la versión anterior, gestionado en desarrollo mediante `ddl-auto=update`; esta migración es incremental, no una migración completa del esquema histórico.

Respaldar o crear una rama de Neon antes del primer arranque actualizado. El usuario de base debe poder crear tablas y alterar routine_quests. No se debe apuntar esta configuración a una base distinta de Level & Lift. Para producción corresponde versionar también el esquema base y pasar a validate.

## Configurar IA

Se reutiliza OpenAI Responses API mediante WebClient. Configurar **solo en el proceso del backend**:

```text
APP_AI_PROVIDER=openai
APP_AI_ENABLED=true
APP_AI_MODEL=<modelo disponible elegido para el proyecto>
OPENAI_API_KEY=<clave secreta>
```

Sin esos valores, Progreso muestra que no se pueden generar sugerencias y conserva las guardadas. No hay clave ni modelo de pago incluido. Las pruebas usan respuestas locales de contrato, sin consumo real.

Se envía un resumen acotado de la rutina y hasta cinco entrenamientos recientes, sin ID de cuenta, token ni motivo de la pausa. Los nombres de ejercicios/rutinas son datos del usuario. Se solicitan respuestas cortas y store=false. Se reutiliza una respuesta cuando el contexto no cambió durante el día y se permiten hasta diez respuestas nuevas por atleta/día. Un control por IP complementa ese límite. Las solicitudes en curso se coordinan por usuario dentro de una instancia; un despliegue de varias instancias requiere centralizar ese control. El historial de consulta devuelve las cien sugerencias más recientes, sin borrar el resto.

La caída del proveedor no revierte ni bloquea el registro de entrenamiento. La solicitud remota no se ejecuta dentro de la transacción de completar misiones.

## Arquitectura

- Dominio: `core/planning`, `ComplianceStreak`, `RoutineQuest`, `TrainingSuggestion`.
- Aplicación: `TrainingPlanningService`, `ProgressionService`, servicios de registro y finalización.
- Entrada: `TrainingPlanningUseCase`, `ProgressionUseCase` y los puertos existentes.
- Salida: `PlanningRepositoryPort`, `SuggestionRepositoryPort`, `AiRecommendationPort`, repositorios de misiones/jugador.
- Adaptadores: controladores HTTP, JPA/Neon y proveedor IA. `PlanningTransactionAdapter` coordina bloqueos y atomicidad fuera del núcleo. `HexagonalConfig` conecta implementaciones.
- Flutter: pantallas → providers → repositorios → TrainingApi. El servidor decide fechas de negocio, cumplimiento y recompensas.

## Nuevos endpoints autenticados

- POST `/api/planning/schedule`: requestKey, title, exercises y dates; o start/end/weekdays (lunes=1)/intervalWeeks.
- POST `/api/planning/copy-week`: requestKey, sourceWeek, weeks.
- PUT `/api/planning/session`: questId, date/title/exercises opcionales, futureSeries y cancel.
- POST `/api/planning/pause`: end opcional y reason PERSONAL/HEALTH/AGENDA.
- POST `/api/planning/resume`.
- GET `/api/progression`: cumplimiento, pausas, sugerencias, disponibilidad de IA y fecha/zona del servidor.
- POST `/api/progression/recommendation`: questId o exercise opcionales; sin ambos usa el progreso general.

requestKey identifica un envío: reintentarlo con los mismos datos devuelve las sesiones existentes; cambiar el contenido exige otra clave. Guardar ejercicios sigue siendo PUT con valores absolutos, por lo que repetirlo no acumula series.

## Verificación

`mvnw.cmd test` usa H2 aislada. Pruebas de dominio: recurrencia, reintentos, copias, propiedad, reprogramación, pausa/reanudación, rachas y caché IA. Integración HTTP: sesiones reales, persistencia, actualización repetida de ejercicios, pausas y finalización.

`flutter analyze` y `flutter test` incluyen errores/reintentos del diálogo y liberación del estado de carga. La compilación APK y estas pruebas no sustituyen una revisión final en teléfono con el backend y las credenciales reales del proveedor.

Verificación de esta entrega: 18 pruebas Java en H2, 3 pruebas HTTP adicionales sobre PostgreSQL 18 temporal con Flyway, 15 pruebas Flutter y análisis sin incidencias. Se compiló `level_and_lift_app/build/app/outputs/flutter-apk/app-debug.apk`. Se comprobó también la migración sobre una tabla antigua ficticia con una fila conservada. El PostgreSQL de prueba está aislado de Neon y se detuvo al finalizar.
