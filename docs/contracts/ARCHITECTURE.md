# Level & Lift | Acuerdos para la segunda entrega

La fase 0 fija los contratos de trabajo. El código de partida es el monolito Java 21 en `backend/src` y Flutter en `frontend`. Los puertos y componentes de la tabla describen el destino de la migración. Hoy el monolito atiende en 8080 con su configuración local.

## Componentes y responsables

| Carpeta bajo backend/ | Puerto interno | Tecnología | Responsabilidad | Issues |
|---|---:|---|---|---|
| api-gateway | 8080 | Spring Cloud Gateway | Freddy, entrada HTTP, rutas, validación y errores | #1 |
| services/auth-service | 8081 | Java 21 y Spring Boot | Edith, cuentas y sesiones | #13 |
| services/training-service | 8082 | Java 21 y Spring Boot | Freddy, planes, pausas, ejercicios y cierre | #3, #6, #7 |
| services/gamification-service | 8083 | Java 21 y Spring Boot | Edith, HP, XP, rangos, récords y logros | #14, #19 |
| services/progress-service | 8084 | Python y FastAPI | Edith, cumplimiento, inactividad y evolución | #15, #20 |
| services/ai-service | 8085 | Python y FastAPI | Freddy, conversaciones y borradores con Ollama | #4, #8 |
| services/notification-service | 8086 | Node.js y Express | Edith, bandeja, preferencias y recordatorios | #16 |
| infrastructure/rabbitmq | 5672 | RabbitMQ | Freddy publica y Edith coordina consumidores | #5, #17 |

Cada servicio de negocio organiza el dominio y los casos de uso en el núcleo. Los puertos definen las operaciones de entrada y las dependencias de salida. Los adaptadores conectan HTTP, persistencia y mensajería. Cada servicio incluye sus dependencias, migraciones, Dockerfile, pruebas y un `GET /health` interno con 200 si está listo o 503 si faltan recursos imprescindibles. El fallo de Ollama afecta a la generación de IA y permite seguir entrenando.

## Orden de integración

1. **Base.** Verificar en el monolito el flujo de registro, planificación, ejecución y cierre. Mantener los identificadores y las respuestas que consume Flutter.
2. **Gateway, #1 y #2.** Al activar el Gateway, iniciar el monolito con `SERVER_PORT=8090`. Con `ROUTING_MODE=legacy`, reenviar las rutas públicas de la aplicación al monolito conservando método, ruta, consulta, contenido y token. El monolito valida la sesión. Probar el Gateway desde Android con `adb reverse tcp:8080 tcp:8080`.
3. **Extracción.** Desarrollar los servicios en paralelo con contratos simulados. Antes de mover tráfico real, verificar la [transición de sesiones](AUTHENTICATION.md), la migración de cada conjunto de datos y los consumidores. Un solo componente escribe cada conjunto de datos durante el cambio.
4. **Destino.** Con `ROUTING_MODE=services`, aplicar la [tabla de rutas](API_CONTRACTS.md). Probar la aplicación a través del Gateway con el monolito detenido. Cuando los flujos y la migración pasen las pruebas, retirar la ruta temporal y el código sustituido.

## Infraestructura

Freddy mantiene el futuro `compose.yaml` de la raíz. El Compose actual de `backend/` solo define PostgreSQL local. En la red Docker se usan los nombres de servicio de la tabla. Publicar el Gateway en el anfitrión. Si se habilita la consola de RabbitMQ, restringir 15672 a localhost. Ollama corre en el anfitrión en 11434 y solo IA necesita acceso a él.

La [plantilla de entorno](../../.env.example) define nombres destinados al nuevo Compose. Cada contenedor recibirá solo las variables correspondientes. Para servicios ejecutados directamente en Windows, sustituir los nombres de red de Docker y `host.docker.internal` por `127.0.0.1` según corresponda. Flutter lee `API_BASE_URL` mediante `--dart-define`. La plantilla por sí sola no activa servicios.

## Acuerdos relacionados

- [Sesiones y pruebas de integración de #1 y #13](AUTHENTICATION.md)
- [Peticiones y respuestas de Flutter](API_CONTRACTS.md)
- [Eventos, entrega y consistencia](EVENTS.md)
- [Propiedad y migración de datos](DATABASES.md)
- [Ramas, revisiones y responsabilidad de archivos](GIT_WORKFLOW.md)
