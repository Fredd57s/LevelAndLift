# IA con Ollama, issue 4

El servicio FastAPI atiende en el puerto interno 8085. Chat y recomendaciones usan el mismo modelo local. Los casos de uso dependen de puertos para el modelo, el contexto deportivo y la persistencia. La configuración de Compose declara el perfil ai y deja el Gateway en modo legacy durante la migración.

## Contrato HTTP

Todas las rutas de usuario requieren Bearer. Autenticación valida la sesión y entrega el identificador del propietario. Entrenamientos y Progreso reciben el mismo token para resolver su parte del contexto.

| Método y ruta | Entrada o respuesta |
|---|---|
| POST /api/ai/chat | Recibe messages y conversationId opcional. Devuelve answer y conversationId. |
| GET /api/ai/conversations | Lista id, title, createdAt y updatedAt. Parámetros limit y offset, con valores iniciales 20 y 0. |
| GET /api/ai/conversations/{id} | Devuelve título, fechas y mensajes de la conversación propia. |
| DELETE /api/ai/conversations/{id} | Borra la conversación propia y responde 204. Un ID ajeno devuelve 404. |
| POST /api/progression/recommendation | Recibe questId y exercise opcionales. Devuelve id, ownerId, questId, fingerprint, title, recommendation y createdAt. |
| GET /internal/ai/suggestions | Devuelve hasta diez sugerencias guardadas del atleta autenticado. Progreso consulta esta ruta directamente dentro de Docker. |
| GET /health | Responde 200 si la base de IA está preparada y Ollama tiene el modelo solicitado. Responde 503 si alguno falta. También verifica que puede leer el contexto autorizado de T03 con su secreto dedicado. |

```json
{"messages":[{"role":"user","content":"¿Cómo organizo tres días de entrenamiento?"}]}
```

Para continuar, enviar conversationId junto al siguiente mensaje user. El servicio recupera su propio historial y entrega al modelo los últimos once mensajes como máximo. Las solicitudes sin ID abren una conversación nueva con la última pregunta user. El historial de asistentes procede del servidor. Flutter conserva el ID durante el chat activo y lo reinicia al cambiar de usuario o iniciar un chat nuevo. El historial queda disponible por API. Su pantalla en Flutter queda pendiente.

Una sugerencia idéntica para el mismo atleta y día en America/Guayaquil reutiliza el resultado anterior. El límite es de diez sugerencias nuevas por día. Los errores del modelo devuelven 503 y las respuestas fallidas no consumen cuota. Los textos del chat se guardan en la base de IA.

## Contexto entre servicios

Se propone para #15 `GET /internal/progress/metrics` con Bearer. Devuelve compliance y stagnatedExercises del propietario, sin consultar IA. Mientras falta esa ruta, una recomendación general o de misión puede usar solo las sesiones de Entrenamientos. Una sugerencia por estancamiento requiere que Progreso confirme el ejercicio. El modelo recibe nombres de ejercicios, objetivos, ejecuciones y contadores permitidos. Los tokens e identificadores del atleta quedan fuera del mensaje al modelo.

## Arranque

Preparar `level_ai` siguiendo la [guía de infraestructura](../../infrastructure/README.md). Aplicar `migrations/V1__ai.sql` y después `migrations/V2__conversation_profile_revision.sql` una sola vez cada una, con el propietario de migraciones y una conexión directa con TLS. Desde esta carpeta, con un servicio libpq privado llamado ai_migracion, ejecutar:

```powershell
psql -X --dbname=service=ai_migracion --single-transaction -v ON_ERROR_STOP=1 -f migrations/V1__ai.sql
psql -X --dbname=service=ai_migracion --single-transaction -v ON_ERROR_STOP=1 -f migrations/V2__conversation_profile_revision.sql
```

Configurar AI_DATABASE_URL en el .env raíz con el rol level_ai_app. Mantener Auth y Entrenamientos en la red de Compose para las pruebas de usuario. Progreso se integra cuando implemente la ruta acordada. Con Ollama iniciado en Windows y el modelo local instalado, ejecutar desde la raíz:

```powershell
docker compose --profile ai up -d --build --wait
docker compose exec ai-service curl -fsS http://127.0.0.1:8085/health
```

El perfil inicia IA sin publicar su puerto. En modo services las rutas públicas pasan por el Gateway. En modo legacy, Flutter sigue usando el monolito. Para validar Ollama desde el contenedor se puede consultar `http://host.docker.internal:11434/api/tags`. El modelo acordado es [Qwen3 4B Instruct Q4_K_M](https://ollama.com/library/qwen3:4b-instruct-2507-q4_K_M).

## Pruebas

Las pruebas usan una base PostgreSQL desechable con V1 y V2 aplicadas y servicios HTTP simulados. Desde esta carpeta, instalar requirements.txt y definir AI_TEST_DATABASE_URL con la conexión de esa base. Ejecutar `python -m unittest discover -s tests -v` en Linux o en el contenedor. Las pruebas vacían las tablas de IA de la base indicada. Con AI_TEST_OLLAMA_URL también se prueban el chat y una sugerencia contra el modelo instalado.

## Perfil y consentimiento T18

Chat y recomendaciones consultan `/internal/training/profile-context/{userId}` en cada petición, usando `TRAINING_PROFILE_CONTEXT_TOKEN`, una credencial dedicada configurada en ambos servicios. No se envían IDs, revisión ni campos no autorizados al modelo. Una lectura inválida o no disponible devuelve 503 y no reutiliza permisos en caché.

V2 añade `profile_revision` a las conversaciones sin cambiar IDs o dueños. Si cambia la revisión, el siguiente chat descarta el historial previo para el modelo y conserva solo la pregunta actual. El control de versión de la conversación sigue protegiendo escrituras simultáneas. [Contrato T03/T04/T13/T22](../../../docs/contracts/ATHLETE_PROFILE.md).

Para desarrollo en Windows con Psycopg asíncrono, iniciar Uvicorn con un bucle compatible:

```text
python -m uvicorn ai_service.main:app --host 127.0.0.1 --port 8085 --loop ai_service.runtime:database_loop
```

Las pruebas con Python 3.13 usan el mismo tipo de bucle. En Docker/Linux el arranque existente sigue siendo válido.
