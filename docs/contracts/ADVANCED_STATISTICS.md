# T20 · Estadísticas avanzadas por periodo y ejercicio

## Propiedad y consulta

Progreso (T15/T20, FastAPI/PostgreSQL) calcula las estadísticas sobre sus proyecciones canónicas de Entrenamientos. `AnalyticsService` contiene las reglas sin FastAPI, SQL ni HTTP; `AnalyticsHistory` es su puerto de lectura. El adaptador PostgreSQL obtiene el historial con una sola consulta por dueño y fechas. Gráfico, resumen, comparación e historial se calculan a partir de esa misma instantánea. La consulta no inicializa usuarios, no escribe proyecciones ni publica eventos de cumplimiento/penalización.

`GET /api/progression/analytics` pasa por el Gateway hacia Progreso en modo `services`. Exige un único Bearer validado por T13 en cada solicitud. No acepta el dueño desde userId de consulta, cuerpo o X-User-Id. Respuestas privadas con `Cache-Control: no-store`; sesión inválida/revocada 401, persistencia o T13 no disponible 503, filtros inválidos 400. No consulta IA ni depende de que Ollama esté disponible.

Ejemplo:

```text
/api/progression/analytics?start=2026-01-01&end=2026-01-31&groupBy=week&exercise=press&limit=50&offset=0
```

| Parámetro | Regla |
|---|---|
| start / end | Fechas ISO YYYY-MM-DD inclusivas, entre 1 y 366 días. Sin horas ni zona del teléfono. Se rechaza el año 9999 para evitar desbordar los límites del calendario. |
| groupBy | week (predeterminado, lunes–domingo) o month (mes calendario). |
| catalogId | UUID opcional; identidad estable del catálogo a través de cambios de nombre. |
| exercise | Nombre histórico sin catalogId, con trim/minúsculas. No mezcla por nombre distintos IDs del catálogo. Incompatible con catalogId. |
| limit / offset | Historial paginado; 1–100 (predeterminado 50) y 0–1.000.000. No cambian los totales ni el gráfico. |

Sin filtro de ejercicio se agregan los ejercicios del atleta manteniendo unidades separadas. La lista `exercises` ofrece claves `catalog:<UUID>` o `name:<nombre>`, nombre conocido más reciente, catalogId nullable y métricas disponibles. Solo contiene ejercicios del dueño. Un filtro sin coincidencias devuelve un rango vacío; no revela la existencia de ejercicios de otra cuenta.

Se limita la lectura a 10.000 sesiones en el rango más su comparación. Si se supera, responde 400 solicitando acotar el periodo; no devuelve un total truncado.

## Fechas y métricas

La zona de negocio es `America/Guayaquil`:

- La evolución y el historial usan la fecha local de `completedAt`, no scheduledDate. Un cierre tardío aparece cuando se ejecutó.
- El cumplimiento usa scheduledDate. Un cierre tardío no cumple el día programado, aunque su ejecución aporte carga/repeticiones en otro rango.
- No se asigna una fecha inventada a una ejecución sin completedAt. No entra en un rango de evolución que no se pueda verificar.
- Solo se muestran resultados de misiones COMPLETED. Pueden contener ejercicios con objetivo incompleto dentro de un cierre parcial permitido; su trabajo registrado sí se conserva en el historial y volumen, con `eligible=false`.

| Campo | Agregación / unidad |
|---|---|
| maxWeightKg | Máximo peso adicional registrado en resultados con weightKg > 0. No representa peso corporal ni una estimación de fuerza. |
| volumeKgReps | Suma de series × repeticiones × peso adicional, solo para ejercicios con carga positiva (kg·rep). |
| bodyweightRepetitions | Suma de series × repeticiones cuando el peso adicional es cero (rep). No se inventa la masa corporal. |
| recordCount / completedSessions | Cantidad de resultados y de misiones distintas con resultados para el filtro. |

Cada resultado indica metric=VOLUME o REPETITIONS y value con su unidad, además de sets, reps, weightKg, elegibilidad, fecha real y fecha programada. Las dos unidades jamás se suman ni se comparan entre sí. Los valores se redondean a seis decimales para la API.

`hasRecords=false` identifica ausencia de resultados. Una magnitud sin registros de su unidad es null, incluso si existe la otra unidad. Un resultado registrado con trabajo cero es 0 y `hasRecords=true`. No se rellena con ceros una semana/mes vacío.

## Cumplimiento

Se conservan la neutralidad y la puntualidad de T15. PAUSED y CANCELLED no entran en el denominador; descansos sin sesiones tampoco. Se agrupa por día y se exige que todas las sesiones relevantes se cumplan a tiempo.

- Sin filtro, se cuentan todas las sesiones activas del día (scope=ALL_SESSIONS).
- Con filtro, se cuentan solo las sesiones que contienen ese ejercicio (scope=EXERCISE). Además del cierre puntual, todas sus apariciones deben alcanzar el objetivo de series, usando la elegibilidad publicada por T03. Un cierre parcial de misión no convierte un ejercicio incompleto en cumplido.
- Un día pasado pendiente es incumplido. El día actual pendiente y los días futuros son pendingDays, no fallos adelantados. El día actual sí cuenta como cumplido si ya se completó todo lo relevante.
- `dueDays = completedDays + missedDays`; `percentage = completedDays / dueDays × 100`. Sin días evaluables, percentage=null.
- Se agregan conteos para obtener el porcentaje total; no se promedian porcentajes de semanas con distinto número de días.

T03 añade ejercicios/catálogo a sus eventos scheduled/rescheduled/cancelled, reutilizando el snapshot existente también usado en completed. La versión de sobre y los bindings no cambian. Las pausas/reanudaciones conservan la información ya proyectada de cada sesión.

Algunas proyecciones anteriores no conservan ejercicios de una sesión pendiente. Si se filtra un ejercicio y existen sesiones activas sin esa información, no se adivina su pertenencia: `coverageComplete=false`, `unclassifiedSessions>0` y porcentaje null. Se conservan los conteos que sí se conocen. El resumen global puede calcularse sin esa pertenencia. La nueva emisión de T03 evita esa carencia para las planificaciones nuevas; no se modifica el pasado sin evidencia.

## Respuesta, periodos y comparación

La respuesta contiene:

- start, end, timeZone, groupBy, exercise y catalogId.
- hasRecords, exercises y summary.
- series: un elemento por semana/mes, incluyendo los vacíos, con sus mismas métricas y cumplimiento. periodStart/periodEnd son límites naturales; start/end son los límites efectivos recortados al filtro. partial indica ese recorte, no que la semana haya alcanzado todos sus objetivos.
- history: total, offset, limit e items. Cada resultado tiene recordId estable dentro de la misión y sus medidas originales. La paginación no reduce el conjunto usado por summary/series.
- comparison: rango anterior, summary y changes por magnitud/cumplimiento.

Si el rango contiene meses completos y groupBy=month, se compara con el mismo número de meses de calendario anteriores (CALENDAR_PERIOD), aunque tengan distinta duración. Semanas completas usan las semanas anteriores. Un rango personalizado o parcial usa inmediatamente los mismos días de duración anteriores (EQUAL_LENGTH). La respuesta y la pantalla muestran los límites concretos.

Cada cambio distingue COMPARABLE, NO_CURRENT_DATA, NO_PREVIOUS_DATA o ZERO_BASELINE. No se calcula un porcentaje infinito con base cero ni se interpreta un dato ausente como cero. Para cumplimiento la diferencia absoluta se expresa en puntos porcentuales.

Caso de referencia: Press el 5/1/2026 con 3×10×10 kg y el 12/1/2026 con 3×10×20 kg produce 2 resultados, volumen total 900 kg·rep y peso máximo registrado 20 kg. Las barras semanales suman 300+600; el historial paginado mantiene ese mismo total y el cumplimiento es 2/2 días (100 %) si ambas misiones cerraron a tiempo.

## Persistencia y activación

`V003__analytics_dates.sql` añade completed_date y su índice por dueño/fecha real. Rellena las fechas verificables con la conversión UTC→America/Guayaquil sin modificar snapshots, UUID, revisiones o marcas. V001/V002 permanecen intactas. Las escrituras posteriores mantienen la columna dentro de la misma transacción de proyección e inbox. El índice previo por fecha programada sirve al cumplimiento.

1. Aplicar V003 con `python -m progress migrate` y la cuenta de migraciones, siguiendo el README de Progreso. En ejecución normal conservar `PROGRESS_RUN_MIGRATIONS=false` y el rol DML.
2. Reconstruir Progreso, Gateway y Entrenamientos. T03 incorpora el detalle de ejercicios a los eventos de planificación, sin cambiar formato v1 ni introducir tipos nuevos.
3. Actualizar Flutter. Entrada: Progreso → Estadísticas avanzadas, ruta protegida `/progress/advanced`.
4. Usar el entorno integrado con enrutamiento services. No se cambian API_BASE_URL ni tokens y no se aplican migraciones sobre bases reales durante las pruebas.

No requiere nuevos secretos ni cambios de topología de RabbitMQ. No añade campos al contexto compartido con IA.

## Verificación

`tests/test_analytics.py` contrasta volumen, peso, carga cero, registros en cero frente a ausencia, zona horaria, cierre tardío, objetivo incompleto, neutralidad, identidad de catálogo, meses de distinta duración, validación, paginación y propietario.

`tests/integration_service.py` usa PostgreSQL/RabbitMQ/T13/Gateway reales; comprueba la consulta por dueño, snapshots de rango conocido, reintentos, ausencia de efectos de escritura, sesión revocada y migración V1→V003 con fechas verificables. `TrainingTest` comprueba el catálogo en los nuevos eventos de planificación. Flutter verifica filtros, respuestas tardías, rutas, unidades y correspondencia entre gráfico/resumen/historial en pantalla de 360 px.

El verificador de Progreso acepta `-PipCaFile <certificados-publicos.pem>` si la red exige una CA adicional para compilar la imagen. Se entrega como secreto temporal de BuildKit; no se copia al repositorio/imagen ni se desactiva TLS.
