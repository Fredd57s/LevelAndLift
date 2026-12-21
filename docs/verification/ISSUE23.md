# Verificación T23 · Autenticación, Gamificación, Progreso y Notificaciones

Rama: feature/23-pruebas-integracion. Base: f492fda. Cambios locales sin commit ni push.

## Resultado final

El comando backend/infrastructure/integration/t23/verify.ps1 terminó con PASS. Ejecución: cd52d45c3e924db29f17af43a37c309f, completada el 20 de diciembre de 2026.

| Suite | Resultado |
|---|---|
| JUnit: Autenticación | 11 aprobadas |
| JUnit: Gamificación | 26 aprobadas, incluida la referencia común T23 |
| JUnit: Gateway | 5 aprobadas |
| Python: regresión unitaria de Progreso | 59 aprobadas |
| Node: operaciones de eventos T17 | 17 aprobadas |
| Node: Notificaciones, unitarias | 49 aprobadas |
| Node: integración T16/T17/T23 con servicios reales | 26 aprobadas: 14 previas, 7 de T17 y 5 de T23 |
| Node: carga útil común T23 | 1 aprobada |
| pytest: consultas HTTP/SQL con servicios activos | 8 aprobadas |
| pytest: referencia Python y verificación de evidencias de la misma ejecución | 11 aprobadas |

Total: **213 pruebas aprobadas, sin omisiones en la ejecución completa**. Cada suite se cuenta una vez; las ocho pruebas de pytest en vivo también se verifican mediante un caso de orquestación Node. No se ejecutó Flutter porque T23 no lo modifica.

Se verificaron además las copias del contrato común de eventos, la configuración Compose y el CLI de migraciones de Notificaciones con bases desechables. Las imágenes de los servicios no se reconstruyeron: se ejecutaron los servicios compilados como procesos del host; Docker proporcionó PostgreSQL y RabbitMQ.

## Flujo persistido de referencia

Las dos misiones de sentadilla 3×10×20 kg y 3×10×30 kg, del mismo día y con 1000 XP base por misión, dejaron:

- Dos recompensas: 1000 y 1500 XP; la segunda incluye el primer récord.
- Jugador en nivel 2, con 1500 XP del nivel actual, 100 HP y un récord personal.
- Dos reservas SETTLED y cero recompensas pendientes.
- Dos sesiones completadas en Progreso; volumen de 1500 kg·rep y una racha de un día.
- Dos avisos de misión, uno de nivel y uno de récord.
- La otra cuenta conserva XP cero, historial vacío y ninguna notificación del atleta.

Las entregas repetidas con el mismo eventId y con otro eventId para la misma misión conservaron estos resultados. Las lecturas HTTP se contrastaron con las tablas de cada servicio. Los eventos de Java/Python se localizaron en sus outboxes y en los inboxes de los consumidores correspondientes; el registro confirmado de Auth llegó a Gamificación.

## Reglas y fallos comprobados

- Revocación y vencimiento producen 401 tanto en las rutas directas de los cuatro servicios como en Gateway. Otra sesión válida permanece operativa.
- Un día incumplido revisado varias veces, incluso tras reiniciar Progreso, genera una penalización y un evento de incumplimiento. HP pasa de 100 a 85; la recuperación confirma 100 HP y su fecha; repetirla devuelve 409.
- Progreso apagado conserva una sesión pendiente mientras Gamificación y Notificaciones procesan el cierre. Al volver, recupera la entrega y mantiene una sola proyección.
- La lectura de un aviso sobrevive al reinicio de Notificaciones. Repetir el PUT conserva el primer read_at y el conteo de pendientes sigue en cero.
- Los casos T17 verifican commit sin ack y reinicio para Java/Python/Node, entrega pendiente al apagar consumidores, versión inválida observable y replay dirigido tras agotar reintentos.
- La regresión de Progreso cubre además neutralidad de pausas/cancelaciones, rachas, semanas incompletas y zona horaria.

## Cargas útiles compartidas

Los tres lenguajes consumen fixtures/mission-events.json: carga adicional, peso corporal con UTF-8, cierre parcial 4/5 con instante cercano a medianoche y microsegundos, versión inválida y origen incorrecto.

JUnit y Python comprueban también elegibilidad por ejercicio. Los JSON de Java/Node se comparan con la misma referencia interpretada por Python. Los tres casos válidos preservan identificadores, revisión, fecha, instante y medidas. Las reglas específicas de cada dominio no se fuerzan a tener una implementación idéntica.

## Reproducción y evidencias

Desde la raíz con Java 21/Maven, Python 3.13, Node 24 y Docker Desktop Linux:

```powershell
.\backend\infrastructure\integration\t23\verify.ps1
```

El verificador acepta -MavenCommand y -PythonCommand. Las credenciales y los puertos se generan por ejecución. Las variables se restauran y los recursos propios se eliminan al finalizar. No necesita el entorno manual de integración, Ollama ni archivos .env.

La ejecución aprobada dejó en backend/infrastructure/integration/t23/target/cd52d45c3e924db29f17af43a37c309f los archivos java.json, node.json, services.json, live-pytest.xml, pytest.xml y summary.json. Cada reporte corresponde a ese runId; archivos antiguos o incompletos no producen un PASS. Los target están ignorados por Git y las evidencias JSON no contienen tokens, contraseñas ni cadenas de conexión.

## Alcance y observaciones

Autenticación, Gamificación, Progreso, Notificaciones y Gateway son reales. Entrenamientos y sus instantáneas de reconciliación se simulan por contrato; esta batería no certifica todo T03 ni un despliegue completo en la nube.

Las comprobaciones funcionales de sesión consultan cada ruta secuencialmente y exigen 401. Una primera ejecución con nueve validaciones simultáneas observó 503/504 por timeout; la capacidad bajo carga requiere una prueba específica. Se mantienen las pruebas concurrentes de efectos de negocio y el rechazo seguro ante dependencias caídas.

Se corrigió la limpieza del fixture para reconocer procesos ya terminados por señal y evitar esperar repetidamente su salida. También se espera PostgreSQL por TCP y se seleccionan las rutas de ejecutables según el sistema operativo.

T23 no cambia endpoints, reglas de producción, migraciones, secretos ni la configuración de conexión de Flutter. [Guía de ejecución y matriz de cobertura](../../backend/infrastructure/integration/t23/README.md).
