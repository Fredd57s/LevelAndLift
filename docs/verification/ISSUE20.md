# Verificación T20 · Estadísticas avanzadas

Rama: `feature/20-estadisticas-avanzadas`. Base: `7f6ad8b`.

Implementación local sin commit ni push. No se aplicaron cambios a bases reales, secretos o direcciones de conexión de Flutter.

## Resultados

| Comprobación | Resultado |
|---|---|
| Progreso, pruebas unitarias | 59 aprobadas, incluidas 15 de estadísticas |
| Progreso, integración con PostgreSQL, RabbitMQ, T13, T14 y Gateway reales | 17 aprobadas, incluidas cuatro de T20 |
| Autenticación, Maven | 11 aprobadas |
| Gamificación, Maven | 25 aprobadas |
| Gateway, Maven | 5 aprobadas |
| Entrenamientos, Maven | 22 aprobadas; incluyen perfil y detalle de ejercicios en eventos de planificación |
| Flutter, suite completa | 43 aprobadas, incluidas ocho de T20 |
| Flutter, análisis estático | Sin observaciones |
| Docker de Progreso | Imagen construida y arrancada; salud correcta, UID Linux 10001 y rol PostgreSQL limitado a DML |
| Migraciones y Compose | CLI migrate y configuración Compose válidos; actualización desde V001 y repetición de migraciones comprobadas |

Total: **182 pruebas aprobadas**, además de las comprobaciones de imagen, migraciones, Compose y análisis estático. No se ejecutaron en esta tarea todas las suites independientes de los demás microservicios. En la integración de Progreso los extremos de Entrenamientos e IA son simuladores de contrato; Entrenamientos se verificó por separado.

## Evidencia funcional

- Dos ejecuciones de Press (5/1/2026: 3×10×10 kg; 12/1/2026: 3×10×20 kg) producen 900 kg·rep, máximo de 20 kg, barras de 300 y 600 y dos resultados en el historial. El resumen no cambia al paginar.
- El endpoint real de Gateway rechaza sesiones ausentes o revocadas, aísla dos cuentas y no modifica el outbox al consultar estadísticas. Los eventos repetidos mantienen un único historial.
- Los ejercicios sin carga se miden en repeticiones; un resultado registrado en cero se distingue de la ausencia de resultados. Se verifican límites de zona horaria, cierre tardío y objetivo de ejercicio incompleto.
- Los meses completos se comparan con meses de calendario anteriores incluso con distinta duración. Los rangos parciales comparan el mismo número de días. Las semanas/meses vacíos permanecen visibles.
- V003 conserva los snapshots y deriva completed_date en America/Guayaquil; se prueba el límite UTC que corresponde al día anterior local.
- Flutter se prueba a 360 px con cinco semanas naturales, periodos vacíos, selección de filtros, respuestas tardías, cambio de cuenta, ruta protegida y correspondencia de totales con y sin carga.

## Reproducción

En `backend/services/progress-service`:

```powershell
python -m unittest discover -s tests -p 'test_*.py' -v
.\scripts\verify.ps1
```

El verificador usa recursos Docker desechables, tres bases separadas y reglas Java de referencia. Tras simular una caída de PostgreSQL espera la recuperación de todos los servicios implicados antes del siguiente caso. Si la red requiere una CA adicional, admite `-PipCaFile <archivo-publico.pem>` como secreto de BuildKit, conservando TLS y sin añadir certificados al repositorio o imagen.

En `frontend`: `flutter test` y `flutter analyze`. Para Entrenamientos: `mvn -f backend/services/training-service/pom.xml test` con Java 21 y Docker disponibles.

## Despliegue y límites

Aplicar `V003__analytics_dates.sql` mediante `python -m progress migrate` con la cuenta de migraciones, antes de actualizar Progreso. Reconstruir Progreso, Gateway y Entrenamientos y actualizar Flutter. No se necesitan nuevos tokens, tipos de evento o bindings. La consulta funciona por Gateway en modo services.

Las sesiones históricas sin detalle de ejercicios permiten el cumplimiento global, pero no demostrar el cumplimiento de un ejercicio concreto: ese porcentaje se presenta sin datos con cobertura incompleta. Las fechas de rendimiento corresponden a la ejecución; las de cumplimiento corresponden a la planificación. El máximo por consulta es 366 días y 10 000 sesiones contando el rango anterior; sobrepasarlo requiere acotar el filtro, sin devolver totales truncados.

[Reglas y contrato completos](../contracts/ADVANCED_STATISTICS.md).
