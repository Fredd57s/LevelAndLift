# Persistencia y migración en Neon

La versión base comparte una conexión PostgreSQL. Para #2, verificar con la cuenta de Neon la capacidad de crear las seis bases propuestas y un rol de aplicación restringido por servicio antes de provisionar. Registrar cualquier ajuste de aislamiento con ambos integrantes antes de implementarlo.

| Base propuesta | Servicio propietario | Datos autoritativos | Variables en la raíz |
|---|---|---|---|
| level_auth | auth-service | Cuentas, hashes y sesiones | AUTH_DB_URL, AUTH_DB_USER, AUTH_DB_PASSWORD |
| level_training | training-service | Planes, pausas, misiones, objetivos, ejecuciones, catálogo, plantillas y perfil deportivo | TRAINING_DB_URL, TRAINING_DB_USER, TRAINING_DB_PASSWORD |
| level_gamification | gamification-service | Jugador, HP, XP, rangos, recompensas, récords, logros y recuperación | GAMIFICATION_DB_URL, GAMIFICATION_DB_USER, GAMIFICATION_DB_PASSWORD |
| level_progress | progress-service | Proyecciones de sesiones, rachas, incumplimientos y métricas | PROGRESS_DATABASE_URL |
| level_ai | ai-service | Sugerencias, cuotas y conversaciones por atleta | AI_DATABASE_URL |
| level_notifications | notification-service | Avisos, preferencias, lectura y recordatorios | NOTIFICATION_DATABASE_URL |

Edith desarrolla el perfil de #18 dentro de Entrenamientos en coordinación con Freddy. Compartir solo los campos autorizados con IA. Cada productor posee su outbox y cada consumidor su registro de entregas. Progreso calcula las rachas y Gamificación almacena una copia para la pantalla del jugador.

## Conexión y propiedad

- Cada proceso recibe solo su conexión TLS desde el entorno. Usar una URL JDBC para Spring y una URI PostgreSQL para Python y Node.js. Configurar las variables indicadas en [la plantilla](../../.env.example) con los datos privados de cada entorno.
- Aislar los roles en Neon. Probar que cada rol accede a su base y que el acceso a los datos de los demás se rechaza. Diferenciar los permisos para aplicar migraciones de los permisos ordinarios de ejecución.
- Nombrar tablas y columnas en snake_case. Referenciar otros dominios con identificadores estables. Resolver las consultas externas mediante API o proyecciones alimentadas por [eventos](EVENTS.md).
- Cada servicio versiona su esquema y sus migraciones. Comprobar tanto la creación desde cero como la actualización de datos previos.

## Ensayo de migración

1. Preparar una copia aislada y comprobar su restauración. Inventariar conteos, identificadores, restricciones y relaciones de ejercicios antes de escribir en los destinos.
2. Trasladar app_users a Autenticación, players a Gamificación, routine_quests con sus ejercicios, training_plans y training_pauses a Entrenamientos, training_suggestions a IA e inbox_messages a Notificaciones. Conservar hashes, UUID, fechas, estados y claves de solicitudes.
3. Reconstruir Progreso desde el historial, incluyendo pausas y cambios de fecha. Importar las marcas de inactividad ya revisada y de recompensas históricas para impedir que el arranque vuelva a descontar HP o sumar XP. Conservar rangos y mejores rachas conocidas.
4. Comparar conteos y totales por usuario, comprobar referencias y probar una cuenta migrada. Repetir la carga para detectar duplicados. Ensayar el retorno a la versión previa antes del corte.
5. Coordinar una ventana de cambio, detener escrituras antiguas, aplicar el último delta y verificar el destino antes de abrir el tráfico. Si ya hubo escrituras nuevas, reconciliarlas antes de volver a la base anterior.
