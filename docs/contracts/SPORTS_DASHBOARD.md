# Panel deportivo T21

## Fuentes por Gateway

| Indicador | Consulta pública | Dueño del dato |
|---|---|---|
| Calendario, sesiones activas/completadas/pausadas/canceladas | GET /api/quests | Entrenamientos T03 |
| Rachas, días cumplidos/planificados y pausas | GET /api/progression | Progreso T15 |
| Nivel, rango, XP y HP | GET /api/player/stats | Gamificación T14 |
| Recompensas en proceso | GET /api/player/rewards | Gamificación T14 |
| Comparativas e historial por ejercicio con fechas | GET /api/progression/analytics | Progreso T20 |

Todas las consultas pasan por TrainingApi y API_BASE_URL al Gateway, utilizando la sesión Bearer. La configuración de conexión de Flutter permanece intacta. El cliente no envía identificadores de propietario para estas lecturas.

Inicio y Progreso comparten SportsDashboardProvider. Sus secciones de Progreso, Entrenamientos, jugador y recompensas tienen datos, carga y error independientes. Una respuesta lenta no impide representar las otras. Una actualización fallida conserva el último dato de esa cuenta y lo identifica como antiguo. Un fallo inicial no se convierte en cero ni en una lista vacía. Los reintentos de cada sección están disponibles sin cerrar la pantalla.

El calendario cuenta sesiones; el objetivo de cumplimiento cuenta días y procede de Progreso. No se obtiene el cumplimiento dividiendo sesiones ni copiando la racha de la proyección eventualmente consistente de Gamificación. Pausas y cancelaciones aparecen neutrales en el calendario. Las fechas sin scheduledDate se interpretan a partir de completedAt en America/Guayaquil, independientemente de la zona del teléfono.

La comparativa y el historial reutilizan la pantalla protegida de T20, accesible desde Inicio y Progreso, incluyendo sus filtros de fecha, ejercicio y semana/mes. No se añade un segundo cálculo de estadísticas en Flutter.

## GET /api/player/rewards

Respuesta 200:

```json
{"pendingCount": 1}
```

La identidad se resuelve desde la sesión mediante el mismo adaptador de T13 usado por stats. Un userId en la consulta no cambia el dueño. Sin sesión válida o después de revocarla se responde 401. La respuesta utiliza Cache-Control: no-store.

pendingCount cuenta únicamente reservas del dueño en estado AUTHORIZED, pendientes de liquidación o de reconciliar el cierre. No cuenta RELEASED ni SETTLED. Es una lectura sin modificaciones en jugador, inbox u outbox; conserva los puertos y adaptadores de Gamificación. No exige migraciones: utiliza game_reservations y su estado existentes.

Una autorización puede existir mientras Entrenamientos confirma su transacción o la reconciliación determina su resultado. Por ello el contador representa cierres en proceso, no una cantidad de XP prometida ni una garantía de confirmación de todas las sesiones. La interfaz no simula XP, logros ni bonificaciones. Un fallo del endpoint se muestra como estado desconocido; cero solo se representa después de una respuesta válida.

## Actualización y consistencia

- Entrar en Inicio/Progreso o actualizar manualmente consulta las cuatro fuentes.
- Después de confirmar una sesión desde Misiones, el panel se actualiza aunque el procesamiento de eventos siga pendiente.
- Después de pausar/reanudar se recargan progreso, misiones, XP/HP y recompensas. El estado de pausa se deriva de las fechas de Progreso, no de que exista una sesión pausada en otra fecha.
- Después de una mutación se realizan como máximo tres comprobaciones adicionales, con esperas de 2, 5 y 10 segundos entre rondas. Si se detectan pendientes al abrir el panel también se comprueba de forma acotada.
- Una entrada o actualización manual inicia un nuevo presupuesto acotado de comprobaciones; las rondas automáticas no lo reinician.
- Al agotarse las comprobaciones, un pendiente sigue visible y permite actualización manual. No se declara liquidado por tiempo transcurrido.
- Al pasar la app a segundo plano se cancelan las comprobaciones programadas. Al volver al primer plano se recargan las fuentes.
- Al cambiar de cuenta/cerrar sesión se limpian datos, avisos y sugerencias, se cancelan comprobaciones y se ignoran las respuestas antiguas. Las peticiones activas de la misma generación se comparten; las anteriores a una mutación no pueden reemplazar la nueva lectura.

La consistencia entre servicios es eventual: no existe una transacción HTTP conjunta de las cuatro fuentes. El indicador permite explicar esa ventana al atleta.

## Despliegue

Reconstruir Gamificación y Gateway y actualizar Flutter. El Gateway añade GET /api/player/rewards a su ruta de Gamificación en modo services. No se añaden secretos, tipos/versiones de evento ni bindings RabbitMQ.

T21 no crea una migración V004 ni modifica V003. Las migraciones propias de T14 y la V003 de Progreso introducida en T20 deben estar aplicadas según sus procedimientos existentes. El nuevo endpoint debe desplegarse antes o junto a Flutter; con un servidor anterior se mostrará indisponible el indicador de recompensas, conservando las demás secciones.

## Verificación

Flutter comprueba cargas independientes, conservación de últimos datos con error, reintento por sección, cambio de cuenta durante peticiones, cierre de sesión, reintentos acotados, retorno a primer plano, neutralidad/fechas de calendario, contratos de transporte, pausa/reanudación y cierre de misión con XP diferida.

ServiceIntegrationIT comprueba el endpoint por Gateway con T13 y PostgreSQL reales: aislamiento de dos cuentas, revocación, caché desactivada, ausencia de escrituras y transiciones AUTHORIZED→SETTLED/RELEASED con cierre repetido sin duplicación.
