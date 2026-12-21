# T23 · Integración de los cuatro servicios de Edith

Desde la raíz del repositorio, con Java 21/Maven, Python 3.13, Node 24 y Docker Desktop Linux disponibles:

```powershell
.\backend\infrastructure\integration\t23\verify.ps1
```

Se pueden indicar ejecutables explícitos:

```powershell
.\backend\infrastructure\integration\t23\verify.ps1 -MavenCommand mvn -PythonCommand python
```

El comando instala las dependencias de prueba fijadas, compila los servicios y ejecuta JUnit, Node y pytest. Utiliza los verificadores existentes de T16/T17 y añade los casos T23. Los servicios se ejecutan como procesos del host; Docker proporciona PostgreSQL 16 y RabbitMQ 4 desechables. No necesita Ollama, Neon, .env, .env.integration ni servicios de desarrollo previamente arrancados.

## Qué se comprueba

| Área | Comprobación |
|---|---|
| Autenticación | Registro confirmado, sesión válida, revocación y vencimiento; rechazo por los servicios directos y Gateway; otra cuenta sigue válida |
| Gamificación | Dos misiones generan exactamente dos recompensas, una mejora de récord y un cambio de nivel; reservas liquidadas y ninguna recompensa pendiente |
| Progreso | Mismas misiones, días y volumen en PostgreSQL y HTTP; dos sesiones en un mismo día cuentan como un día de racha |
| Notificaciones | Dos avisos de misión, uno de nivel y uno de récord proceden de productores reales; lectura persistida e idempotente después de reiniciar |
| Incumplimiento/recuperación | Una revisión diaria repetida y un reinicio aplican una sola penalización; recuperación confirma HP y fecha; segundo intento diario devuelve 409 |
| Reentregas | Entrega repetida con el mismo eventId y nuevo eventId para la misma misión conservan un efecto de negocio |
| Fallos temporales | Progreso apagado mantiene su entrega pendiente mientras los otros servicios avanzan; al reiniciarse recupera la misión una sola vez |
| Contratos | Java, Python y Node interpretan la misma referencia UTF-8, fechas y resultados; versiones/orígenes incompatibles se rechazan |
| T17 | Commit sin ack y reinicio para los tres lenguajes, reintentos agotados observables, replay dirigido y evento inválido sin bloquear al válido |

El productor de Entrenamientos y sus lecturas de reconciliación son simuladores del contrato de T03; no se pretende verificar aquí toda la implementación de Entrenamientos. Autenticación, Gamificación, Progreso, Notificaciones y Gateway sí son procesos reales, con cuatro bases separadas. Los eventos de registro, nivel, récord y cumplimiento salen de sus outboxes reales.

## Un flujo de misión conocido

Dos misiones del mismo día registran sentadilla 3×10×20 kg y 3×10×30 kg, con 1000 XP base cada una:

- La primera lleva a nivel 2 y deja 0 XP del nuevo nivel.
- La segunda mejora el récord y concede 1500 XP, incluida la bonificación.
- Estado final: nivel 2, 1500 XP, 100 HP, un récord, dos recompensas liquidadas.
- Progreso conserva dos resultados y 1500 kg·rep; la racha y el cumplimiento suman un día.
- La bandeja contiene dos avisos de misión, uno de nivel y uno de récord.
- Otra cuenta conserva XP cero, ningún resultado y ningún aviso de este atleta, incluso enviando userId o cabeceras ajenas.

Las aserciones esperan confirmaciones persistidas e inboxes concretos, no un sleep fijo que podría ocultar una entrega tardía. La revisión del incumplimiento usa un día de hace dos días, evitando depender de la gracia de medianoche. Las pruebas previas de Progreso mantienen los casos de pausas, cancelaciones, semanas incompletas y zona horaria.

## JUnit, pytest y Node

fixtures/mission-events.json es la referencia común, sin copias manuales. JUnit la carga como recurso de prueba de Gamificación; Python usa su decoder y Session.parse; Node usa su decoder y la proyección de sesión. Comparan hechos compartidos, no algoritmos internos que pertenecen a dominios diferentes. La elegibilidad por ejercicio también se verifica en Java/Python. El caso parcial representa cuatro ejercicios completos de cinco, con un resultado incompleto.

Además, test_live_services.py se ejecuta mientras los servicios y las bases siguen vivos. Sus conexiones SQL son de solo lectura; contrasta respuestas HTTP, recompensas, registros, outboxes/inboxes, aislamiento y sesiones inválidas. Las credenciales efímeras se transmiten solo al proceso hijo mediante su entorno, sin guardarlas en las evidencias.

Al terminar, test_contracts.py compara las interpretaciones de Java/Node con la referencia Python y revisa los resultados del flujo. Exige los artefactos de la misma ejecución y que pytest en vivo haya terminado sin fallos ni omisiones. Ejecutar estos archivos fuera del verificador sin sus evidencias no equivale a una integración aprobada.

## Evidencias y limpieza

Cada ejecución crea un directorio nuevo:

```text
target/<runId>/
  java.json
  node.json
  services.json
  live-pytest.xml
  pytest.xml
  summary.json
```

summary.json solo se genera tras finalizar todas las comprobaciones. El runId compartido impide aceptar archivos antiguos. Los JSON contienen hechos de prueba y contadores; no contienen tokens, contraseñas ni cadenas de conexión.

Los logs de procesos y los reportes Maven permanecen en los target de los servicios correspondientes. En particular, target/t23-live-pytest.log de Notificaciones muestra el detalle si pytest falla mientras los servicios están activos. Los target están ignorados por Git.

El verificador heredado crea recursos con nombres/etiquetas únicos level.notif16-test y los elimina en finally. No ejecuta prune, compose down ni migraciones sobre bases reales. Los puertos públicos se asignan al loopback. El wrapper restaura las variables que utiliza.

T23 no introduce endpoints, migraciones ni secretos de producción y no modifica Flutter. En redes con una CA propia, configurar el almacén público de confianza de las herramientas de compilación; no desactivar TLS.
