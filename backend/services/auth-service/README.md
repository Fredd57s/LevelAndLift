# Autenticación — issue #13

Servicio independiente Java 21/Spring Boot, puerto interno 8081. Implementa los contratos de `docs/contracts/AUTHENTICATION.md`, `EVENTS.md` y `DATABASES.md`. No modifica el emisor legacy ni cambia automáticamente `ROUTING_MODE`.

## Límites de responsabilidad

- El núcleo contiene reglas y casos de uso sin imports de Spring, JDBC o RabbitMQ.
- Puertos de entrada: registro, login, validación y cierre de sesión.
- Puertos de salida: cuentas, sesiones, contraseñas, tokens, transacciones, registro de eventos y publicación.
- Adaptadores: HTTP MVC, JDBC PostgreSQL, PBKDF2/SHA-256 y RabbitMQ.
- No depende de jugadores, ejercicios, IA o Firebase. T14 inicializa el jugador a partir de `user.registered`; no se escribe en la base de Gamificación.

## API T01

| Método | Ruta | Resultado |
|---|---|---|
| POST | `/api/auth/register` | 201: `id`, `username`, `token` |
| POST | `/api/auth/login` | 200: mismo contrato |
| POST | `/api/auth/logout` | Bearer válido, 204 sin cuerpo |
| GET | `/internal/auth/validate` | Bearer válido, 200: `userId`, `username` |
| GET | `/health` | 200 listo, 503 si falta acceso al esquema requerido |

Registro/login reciben `{"username":"atleta_demo","password":"ejemplo-local-123"}`. Registro aplica 3–40 caracteres ASCII alfanuméricos o ._-, recorta espacios exteriores y admite contraseñas de 8–128 caracteres. Los nombres distinguen mayúsculas como el monolito: no se convierten a minúsculas ni se fusionan cuentas. Duplicados (también simultáneos) devuelven 409; formato inválido 400; credenciales incorrectas 401.

Solo se acepta un encabezado `Authorization: Bearer <token>`. Las sesiones inválidas, revocadas o vencidas producen 401 con `{"message":"Sesión requerida o expirada"}`. El endpoint interno no se agrega a las rutas públicas del Gateway. El servicio obtiene la identidad de la sesión, nunca de `X-User-Id`, consultas o cuerpos.

## Compatibilidad y sesiones

Se conserva `pbkdf2$iteraciones$saltBase64$hashBase64`: PBKDF2WithHmacSHA256, 256 bits, salt de 16 bytes; se siguen creando hashes con 600000 iteraciones. Los hashes importados se copian literalmente y el login no los recalcula. No se admiten contraseñas antiguas en texto plano: requieren remediación antes de importar.

Los IDs se conservan como cadenas, sin regenerarlos. El Gateway actual deserializa `userId` como UUID: la importación aborta si encuentra un ID incompatible, en vez de cambiar silenciosamente su identidad. Los IDs nuevos son UUID.

El token opaco contiene 32 bytes aleatorios codificados como Base64 URL sin relleno. PostgreSQL almacena únicamente su huella SHA-256, usuario, creación, vencimiento y revocación. La duración fija es ocho horas. No hay cache de validación ni refresh token: la revocación confirmada se comprueba en cada consulta. El logout revoca solo la sesión presentada, no las otras del usuario. Reiniciar el servicio conserva las sesiones nuevas persistentes. Las sesiones antiguas del monolito estaban en memoria y requieren volver a iniciar sesión durante el corte acordado con T01.

## Publicación T05 y creación T14

Registro guarda cuenta, sesión y fila `auth_outbox` en la misma transacción. No devuelve el token si falla el commit. El publicador toma filas mediante `FOR UPDATE SKIP LOCKED`, publica JSON UTF-8 persistente, exige confirmación del broker y utiliza `mandatory` para detectar mensajes sin enrutamiento. Marca `published_at` solo tras ambas comprobaciones. Una caída o falta de binding conserva la fila, con espera creciente hasta 300 segundos; los reintentos mantienen `eventId`.

```json
{
  "eventId":"a5ec3e26-10ab-40cd-a304-197632661742",
  "eventType":"user.registered",
  "version":1,
  "occurredAt":"2026-12-16T12:00:00Z",
  "source":"auth-service",
  "data":{"userId":"550e8400-e29b-41d4-a716-446655440000"}
}
```

Exchange durable topic: `levelandlift.events`; vhost: `levelandlift`; routing key: `user.registered`. T05/T14 deben crear la cola durable del consumidor y su binding. El productor no crea colas de Gamificación ni se atribuye su consumo.

La entrega es al menos una vez: si se confirma el broker pero falla la actualización local, puede repetirse el mensaje. T14 debe guardar su deduplicación por consumidor/eventId y crear el jugador mediante una restricción única de userId, sin reiniciar jugadores existentes. La cuenta puede estar lista antes del jugador; hasta entonces T14 responde 503 con mensaje de inicialización, conforme al contrato.

La salud del servicio depende de PostgreSQL y sus tablas. Un broker temporalmente caído no impide registrar cuentas: los eventos quedan durables y pendientes. No se registran contraseñas, hashes o tokens en eventos o logs.

## Configuración y migraciones

Variables de ejecución: `AUTH_DB_URL` (JDBC), `AUTH_DB_USER`, `AUTH_DB_PASSWORD`; broker mediante las variables `RABBITMQ_*` de la raíz. Usar TLS para Neon. El servicio no recibe conexiones de otros dominios durante su ejecución normal.

Flyway versiona su esquema propio:

- V1: cuentas, sesiones e outbox.
- V2: auditoría de importaciones.

No se habilitan `baseline-on-migrate`, limpieza ni DDL de Hibernate. Nunca apuntar estas migraciones a la base del monolito. El destino es `level_auth`, inicialmente vacío.

En desarrollo, `mvnw spring-boot:run` aplica migraciones con la conexión configurada. Con roles restringidos de Neon, aplicar primero las migraciones desde el anfitrión, usando credenciales de migración fuera de Compose:

```powershell
# Configurar AUTH_DB_URL/USER/PASSWORD y, si corresponde, AUTH_MIGRATION_USER/PASSWORD.
java -jar backend/services/auth-service/target/auth-service.jar --spring.profiles.active=migrate
```

El perfil termina después de migrar. El Compose de ejecución fija `AUTH_RUN_MIGRATIONS=false` y no entrega la clave del propietario al contenedor. `/health` exige que existan las tablas operativas. Para pruebas o desarrollo aislado con un rol propietario puede usarse `AUTH_RUN_MIGRATIONS=true`.

## Importar cuentas del monolito

1. Respaldar y restaurar una copia aislada del origen. Detener escritores durante el corte y comprobar IDs, nombres y hashes.
2. Aplicar las migraciones del destino.
3. Proporcionar temporalmente `LEGACY_DB_URL`, `LEGACY_DB_USER` y `LEGACY_DB_PASSWORD` de un rol de solo lectura sobre `app_users`. No configurar estas variables en el servicio permanente.
4. Ejecutar:

```powershell
java -jar backend/services/auth-service/target/auth-service.jar --spring.profiles.active=import-legacy
```

El importador abre un snapshot de solo lectura, conserva cada ID/nombre/hash y confirma todos los cambios del destino junto con una auditoría de conteos. Aborta y revierte si hay un ID no UUID, hash incompatible o conflicto. Repetir una carga idéntica no duplica usuarios ni cambia credenciales. No lee jugadores ni migra tokens en memoria. No se modifica el origen.

Por defecto no emite eventos de cuentas históricas: T14 migra `players` por separado para conservar HP, XP y logros. Solo si ambos equipos acuerdan inicializar jugadores ausentes, establecer `AUTH_IMPORT_EMIT_EVENTS=true` en la primera carga; publica un registro por cuenta nueva importada. Repetir la importación no duplica ese evento. Esta opción nunca debe usarse para sobrescribir jugadores migrados. No se ejecutó ninguna importación sobre Neon durante el desarrollo.

## Docker y transición

Desde la raíz, construir con el Compose existente y su perfil `auth`. La imagen ejecuta con UID 10001, incluye curl y tiene healthcheck en 8081. No publica ese puerto al anfitrión: solo el Gateway publica 8080.

```powershell
# Mantener ROUTING_MODE=legacy hasta coordinar la migración completa.
docker compose --profile auth up -d --build --wait
```

El Dockerfile permite `AUTH_ARTIFACT_SOURCE=local` en el Compose tras construir `target/auth-service.jar` con Maven en el anfitrión. El valor predeterminado es `build` (compilación dentro de Docker).

`ROUTING_MODE=services` cambia también los destinos de los otros dominios: no activarlo sobre usuarios reales hasta que acepten los mismos tokens e identidades. Para #13, las pruebas inician el Gateway real en modo services con Autenticación real y recursos de prueba; no requieren implementar #14 ni modificar sus reservas de HP.

## Pruebas reproducibles

Unitarias y persistencia aislada H2:

```powershell
.\backend\mvnw.cmd -f backend/services/auth-service/pom.xml test
```

Verificación completa con Docker Desktop Linux y JDK 21:

```powershell
.\backend\services\auth-service\scripts\verify.ps1
```

El script genera credenciales efímeras, crea PostgreSQL y RabbitMQ propios con nombres y etiquetas únicos, empaqueta y prueba el Gateway real, ejecuta `-P integration verify`, valida Compose y construye/arranca la imagen sin root. Las pruebas incluyen expiración, revocación, reinicio, caída de PostgreSQL, caída/reinicio de RabbitMQ, mensajes sin binding, persistencia/redelivery y migración conservando hashes/IDs. No usa `.env` ni bases de producción para las pruebas. Limpia únicamente sus recursos etiquetados; nunca usa `docker compose down` ni `prune`. `-SkipImage` omite solo la construcción de la imagen para diagnóstico.

Puede pasarse `-MavenCommand` con una instalación local de Maven. Si tu red necesita certificados adicionales, configurar un truststore local mediante `MAVEN_OPTS`; no desactivar la validación TLS ni incluir certificados privados en Git.
