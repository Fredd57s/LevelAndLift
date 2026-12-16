# Autenticación | Contrato entre #1 y #13

Freddy implementa el Gateway y Edith gestiona las sesiones. Ambos pueden empezar usando los ejemplos siguientes como respuestas simuladas.

## Acceso desde Flutter

`POST /api/auth/register` y `POST /api/auth/login` son públicas. Reciben JSON con el mismo formato.

```json
{"username":"atleta_demo","password":"ejemplo-local-123"}
```

Registro devuelve 201 y login 200. Ambos usan exactamente las claves que lee Flutter.

```json
{"id":"550e8400-e29b-41d4-a716-446655440000","username":"atleta_demo","token":"token-ficticio"}
```

Registro admite nombres de 3 a 40 caracteres alfanuméricos ASCII, punto, guion o guion bajo y claves de 8 a 128 caracteres. Rechazar datos inválidos con 400, nombre ocupado con 409 y credenciales incorrectas con 401. Guardar el hash y mantener la compatibilidad de las cuentas migradas. El alta y el evento `user.registered` se guardan juntos. Hasta que exista el jugador, Gamificación puede responder 503 con un mensaje de inicialización y Flutter puede reconsultar las estadísticas.

`POST /api/auth/logout` requiere el token, revoca la sesión actual y responde 204 sin cuerpo. Conservar la duración de ocho horas. Persistir una huella del token opaco con usuario, vencimiento y revocación. Excluir tokens y claves de registros y eventos.

## Validación interna en modo services

Para cada ruta protegida el Gateway extrae un único encabezado `Authorization: Bearer <token>` y consulta a Autenticación por la red privada.

```http
GET /internal/auth/validate HTTP/1.1
Host: auth-service:8081
Authorization: Bearer token-ficticio
```

Respuesta 200 de ejemplo. El campo público `id` corresponde al `userId` interno.

```json
{"userId":"550e8400-e29b-41d4-a716-446655440000","username":"atleta_demo"}
```

- Si el token falta, es inválido, venció o fue revocado, devolver 401 con `{"message":"Sesión requerida o expirada"}`. El Gateway detiene la solicitud.
- Ante fallo de conexión o respuesta de validación incompleta, devolver 503. Ante tiempo agotado, 504. Nunca autorizar por defecto.
- El Gateway elimina cualquier `X-User-Id` recibido del cliente y reenvía el Bearer original. Cada servicio protegido comprueba el token con Autenticación antes de usar la identidad y verifica la propiedad de los datos. Autenticación resuelve el token localmente. Esta primera versión acepta el coste de la doble consulta para evitar confiar en encabezados falsificables.
- Solo los servicios internos acceden a `/internal/**`. El Gateway expone exclusivamente la lista pública de rutas de la app. Procesar las solicitudes CORS de preflight por separado.

## Cambio coordinado

La versión base usa `SessionTokens` en memoria y crea un jugador en la misma transacción que registra al usuario. Mantener registro, login, logout y rutas protegidas bajo el mismo emisor hasta que los nuevos servicios acepten la misma identidad. Probar #13 aisladamente mientras el Gateway está en modo legacy. Al cambiar de emisor, pedir un nuevo inicio de sesión y habilitar la creación del jugador por evento con control de duplicados.

## Prueba compartida

1. Registrar dos atletas. Verificar que la sesión A permite consultar los recursos de A.
2. Enviar el token de A junto con un identificador de B en cabecera, consulta o cuerpo. Los recursos de B quedan inaccesibles.
3. Cerrar la sesión A. Repetir la consulta y comprobar 401. B sigue autenticado.
4. Simular caída de Autenticación y verificar que el destino protegido no recibe la petición. Comprobar que desde el Gateway la ruta interna devuelve 404.


## Implementación de #13

El módulo `backend/services/auth-service` implementa estas rutas y respuestas, conserva PBKDF2 y persiste huellas de sesiones opacas con vencimiento de ocho horas. Incluye migraciones, importación auditada de `app_users`, outbox para `user.registered` y pruebas con Gateway/PostgreSQL/RabbitMQ reales. Ver su [guía de ejecución y migración](../../backend/services/auth-service/README.md). La creación del jugador permanece en T14 y no se realiza mediante las reservas de cierre de misiones.
