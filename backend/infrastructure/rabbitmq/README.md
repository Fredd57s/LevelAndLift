# Contrato y operación de consumidores — issue #17

Integra T14 (Java), T15 (Python) y T16 (Node) con un contrato de colas único, validación consistente y una prueba conjunta de recuperación. Reutiliza sus inbox/transacciones y claves de negocio; no introduce tablas compartidas entre dominios ni cambia las reglas de XP, estadísticas o avisos.

## Topología y fuente de verdad

`topology.json` es el contrato versionado. Define el exchange topic durable levelandlift.events, el vhost predeterminado levelandlift, versión de sobre 1, límite de 1 MiB, rutas por consumidor y tres esperas de 1000/5000/15000 ms. Cada consumidor conserva su cola durable independiente:

| Consumidor | Trabajo | Entrega privada | Fallidos |
|---|---|---|---|
| T14 | gamification-service.events | gamification-service.delivery | gamification-service.failed |
| T15 | progress-service.events | progress-service.delivery | progress-service.failed |
| T16 | notification-service.events | notification-service.delivery | notification-service.failed |

Las colas de espera son `<cola-trabajo>.retry.1`, `.2` y `.3`. Cada una expira hacia `work` de su exchange privado; nunca vuelve a difundir el reintento al exchange de dominio. `failed` enruta al fallido de ese consumidor.

Los recursos locales de los tres lenguajes se generan desde el contrato para que cada imagen siga siendo independiente. La misma herramienta mantiene un corpus de eventos válidos/inválidos, ejecutado por los tres codecs:

```powershell
cd backend/infrastructure/rabbitmq
npm ci
node events.mjs copies check
# Después de un cambio coordinado del contrato/corpus:
node events.mjs copies write
```

El verificador falla si una copia difiere. Los consumidores leen las rutas, versión, límite y esperas de sus recursos, en vez de mantener listas distintas en cada lenguaje. El productor T05 debe conservar sobre, eventId y occurredAt originales. La versión es un número entero matemático: 1 y 1.0 representan v1; true y "1" no son versiones. Se exige JSON UTF-8 válido y el productor esperado para cada tipo. Cada dominio valida además los datos que utiliza.

## Persistencia, acuses y reentregas

Cada servicio guarda el cambio y su registro inbox en la misma transacción local. La clave única equivale al par consumidor/eventId porque cada consumidor posee su base. También protege las claves de negocio: misión recompensada, usuario/día penalizado, revisión de sesión y aviso por misión/nivel/ejercicio/semana.

Se acusa el mensaje después del commit. Si se pierde el acuse, se cierra la conexión y RabbitMQ puede volver a entregar el original; la inbox evita repetir el efecto. En Java el acuse queda fuera del bloque que clasifica errores de negocio, evitando convertir un fallo de transporte posterior al commit en otro reintento de aplicación.

En un fallo de negocio transitorio se envía el cuerpo original a la siguiente espera. Un error permanente o tres reintentos agotados se envía al fallido. Ambos envíos son persistentes, mandatory y con publisher confirms: el original solo se acusa después de confirmar que el nuevo destino lo recibió. Si falla ese traspaso, el original conserva su posibilidad de reentrega.

El presupuesto es un intento inicial y hasta tres reintentos de aplicación; una pérdida de conexión puede producir reentregas de transporte adicionales. Esa posibilidad no depende del contador de reintentos y se resuelve mediante inbox y claves de negocio. No se promete entrega física exactamente una vez.

Se conservan los nombres y argumentos de colas classic de T14–T16 para permitir una actualización sin eliminar pendientes. No se convierten colas existentes a quorum ni se eliminan para recrearlas. El dead-lettering classic conserva sus límites frente a un destino no disponible; para alta disponibilidad, T02/T05 deben acordar una transición ensayada a quorum/at-least-once dead-lettering con colas nuevas y drenado. RabbitMQ documenta esa diferencia en su [guía de DLX](https://www.rabbitmq.com/docs/dlx#safety).

## Transporte y diagnóstico uniforme

En la entrada pública se verifican exchange/routing key, cuerpo y, si están presentes, messageId, type, Content-Type y Content-Encoding. El identificador/tipo de AMQP debe coincidir con el sobre. En una entrega privada se comprueba la ruta original conservada. Los mensajes antiguos de las ramas previas siguen admitiendo sus cabeceras de reintento.

Cabeceras comunes de un fallo:

- x-event-consumer, x-event-id y x-event-type.
- x-event-retry-count: número de fallos de aplicación; 4 al agotarse los tres reintentos.
- x-event-failure-category: retry, permanent o exhausted.
- x-event-failure-reason, x-event-first-failed-at y x-event-last-failed-at.
- x-event-original-exchange y x-event-original-routing-key.

Se mantienen además game-retry-count/game-failure, progress-retry-count/progress-failure y notification-retry-count/notification-failure para compatibilidad. El contador recibido de un productor por el exchange público no puede saltarse el presupuesto. Los logs muestran identificador, consumidor, categoría y motivo/código seguro, sin volcar cuerpos, contraseñas o tokens.

Un evento incompatible no se marca como aplicado en la inbox de negocio. Se conserva en su fallido, con el cuerpo original y diagnóstico; el siguiente válido puede avanzar. Si ni el cuerpo ni el transporte permiten identificar un UUID, se usa `unparsed` y el digest permite correlacionar la entrega sin imprimir su contenido.

## Operación sin borrar mensajes

Configurar RABBITMQ_HOST/PORT/USER/PASSWORD/VHOST/EXCHANGE en el proceso. No se carga .env desde el CLI. `topology apply` declara y enlaza idempotentemente; una cola incompatible produce error y no se elimina ni purga.

```powershell
node events.mjs topology apply
node events.mjs stats
node events.mjs peek gamification-service
```

`stats` muestra el número de mensajes listos de trabajo, esperas y fallidos; no representa entregas en vuelo ni la salud de los procesos que consultan mediante basic.get. `peek` obtiene una entrega sin autoack, muestra únicamente metadatos/digest/tamaño y la devuelve a la cola con cierre confirmado del canal. Puede alterar el orden relativo de fallidos; no elimina el mensaje ni muestra el cuerpo.

`peek` distingue el eventId validado del messageId de transporte cuando son contradictorios. Revisar consumidor, motivo y dependencia antes de autorizar un replay. Un evento de versión no soportada o un cuerpo inválido requiere corregir al productor; no editar un cuerpo ya identificado y conservar su eventId.

## Replay dirigido y auditado

Después de corregir la dependencia o autorización que causó un fallo transitorio:

```powershell
node events.mjs replay gamification-service --event-id UUID-EXACTO --audit target/events-replays.jsonl
```

Exige el identificador exacto de la cabecera de la cola de fallidos. Si no coincide, devuelve la entrega y termina con error; no busca ni descarta otros mensajes. Valida el sobre y que el consumidor acepte ese tipo. Publica los mismos bytes en `work` del exchange privado del consumidor, conservando eventId/occurredAt. Normaliza los metadatos de transporte, reinicia su presupuesto y registra replayId, fecha y ruta anterior en cabeceras.

Espera confirms y enrutamiento, escribe/sincroniza una auditoría de metadatos y SHA-256, y solo entonces acusa el fallido original. Si falla la auditoría o se pierde la conexión, pueden quedar la entrega nueva y la anterior: repetir la operación conserva la seguridad por idempotencia. El archivo no contiene el cuerpo ni credenciales. La prueba conjunta comprueba que reprocesar Java no procesa accidentalmente los fallidos de Python o Node.

## Docker y coordinación T02/T05

El perfil `events` de Compose activa la herramienta de operación por separado. Los perfiles de servicios ejecutan `event-topology` con `topology apply` después de que RabbitMQ quede saludable. El arranque espera a que termine esa declaración, de modo que las colas durables ya estén enlazadas cuando publiquen los servicios:

```powershell
# Desde la raíz, con credenciales locales ya configuradas:
docker compose --profile events run --rm event-topology topology apply
docker compose --profile events run --rm event-topology stats
docker compose --profile events run --rm event-topology peek progress-service
```

La herramienta utiliza la red interna y ejecuta sin root. El volumen event-replay-audit conserva su auditoría de `/app/target` entre ejecuciones de Compose. Los consumidores también pueden declarar su topología al iniciar, pero el bootstrap permite dejar colas listas antes de que arranquen para recibir eventos pendientes. No se abre una consola de administración ni un endpoint público de replay.

Si la red usa una CA privada de confianza para el registro npm, construir la imagen con BuildKit y `docker build --secret id=npm_ca,src=ca.pem -t levelandlift-event-topology backend/infrastructure/rabbitmq`. Usar el prefijo del proyecto Compose en el nombre de la imagen. La CA se monta solo durante la instalación de dependencias. Después usar la imagen ya construida con `docker compose up --no-build`.

Para separar cuentas, T02/T05 deben conceder a cada consumidor configurar/leer sus colas, enlazar el exchange de dominio y escribir sus destinos privados; T14/T15 además publican sus eventos de dominio. Autenticación requiere publicar, no leer las colas de otros dominios. La cuenta de bootstrap requiere declarar las tres topologías y la de operación leer el fallido y escribir la entrega privada seleccionada. No se provisionaron credenciales reales desde esta rama.

Cambiar tipos/argumentos de una cola persistida exige una migración de topología coordinada, no un simple redeploy. `apply` no hace cambios destructivos. Las fechas de negocio, estado de Entrenamientos y contratos HTTP de T14–T16 permanecen en sus servicios; T17 solo integra el transporte y el procesamiento repetido.

## Verificación

```powershell
.\scripts\verify.ps1
```

Requiere Node 24, Python 3.13, JDK 21/Maven y Docker Desktop Linux. Primero verifica recursos/corpus y pruebas de operación. Reutiliza el entorno desechable de T16 con cuatro bases separadas, RabbitMQ y T13/T14/T15/Gateway reales, agregando siete casos conjuntos:

1. Declaración idempotente de las tres topologías.
2. Java: caso de uso real confirmado mientras la entrega sigue sin ack; reinicio y una sola recompensa.
3. Python: proyección confirmada sin ack; reinicio y una sola estadística.
4. Node: alerta confirmada sin ack; reinicio y una sola alerta.
5. Mensajes todavía pendientes mientras los tres consumidores están detenidos; recuperación sin duplicar efectos.
6. Evento de versión inválida observable en los tres fallidos y avance posterior de un evento válido.
7. Tres reintentos agotados por consumidor, corrección de dependencias y replay aislado con digest/auditoría y sin cambiar la identidad del evento.

El probe Java está únicamente en src/test y no forma parte de la imagen de ejecución. No se agregaron endpoints de prueba ni interruptores para saltarse la persistencia. La prueba detiene procesos de consumidor, retiene entregas reales sin acuse y ejecuta los casos de uso con sus transacciones propias.

También ejecuta las regresiones existentes de T13–T16/Gateway, construye la imagen de Notificaciones y prueba la imagen de operación dentro de la red aislada. Solo los extremos ausentes de T03 se simulan. No utiliza Neon, .env ni el proyecto Compose real. Limpia únicamente los recursos etiquetados que crea; no ejecuta prune ni purga colas reales. Admite -MavenCommand, -PythonCommand y -SkipImage.
