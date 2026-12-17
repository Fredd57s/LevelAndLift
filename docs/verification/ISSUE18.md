# Verificación T18 · Rama unificada con microservicios

Fecha: 17 de diciembre de 2026. Rama: `feature/18-perfil-personalizado`.

Se incorporó por fast-forward `origin/microservicios` en `f76927bdadd0b5f954c9144b393c1e1c9fb85c58` (merge del PR #32). Los cambios locales de T18 quedaron reaplicados y adaptados encima de esa base. Se conservaron una copia de archivos y un stash de recuperación antes de integrar. No se creó un commit nuevo ni se hizo push.

## Resultados

| Comprobación | Resultado |
|---|---|
| Backend anterior, `mvn -f backend/pom.xml test` | 20 aprobadas |
| Gateway, `mvn -f backend/api-gateway/pom.xml package` | 5 aprobadas |
| Entrenamientos completo más perfil, `mvn -f backend/services/training-service/pom.xml package` | 18 aprobadas; los 12 casos del perfil usan PostgreSQL 16 desechable y los 6 de entrenamientos mantienen sus fixtures H2 |
| IA, `python -m unittest discover -s tests -v` | 9 aprobadas contra PostgreSQL; 1 prueba opcional de Ollama real omitida |
| Flutter, `flutter test --no-pub` | 27 aprobadas |
| Flutter, `flutter analyze --no-pub` | Sin observaciones |
| Flujo real, `backend/infrastructure/integration/verify_profile.py` | Aprobado con Gateway, Auth, Training e IA reales, tres bases propias y modelo HTTP simulado |
| Docker de Entrenamientos | Imagen unificada construida con el jar probado y smoke aprobado: migración, salud, aislamiento, versión, consentimiento, reinicio y revocación |
| Compose | Configuración válida con `.env.example` y contraseña ficticia de RabbitMQ; no se reutiliza ningún secreto de otro servicio para el perfil |
| Git | Sin conflictos pendientes y `git diff --check` sin errores |

Total: **79 pruebas aprobadas y 1 opcional omitida**, además del flujo completo entre servicios.

## Qué quedó integrado

- Perfil dentro del servicio completo de T03, con su interceptor de sesión, base y transacciones. Se eliminó el arranque provisional de T18.
- Módulo canónico fuera del escaneo de componentes de T03, importado una sola vez; el backend previo comparte esas fuentes mediante su adaptador de compatibilidad.
- Contexto autorizado consumido por T04 para chat y recomendaciones. El modelo recibe solo los campos permitidos, sin identidad ni revisión.
- Migración V2 de IA: revisión del perfil guardada con cada conversación. Una revisión distinta invalida el historial usado por el modelo, incluso después de reiniciar IA.
- Credencial `TRAINING_PROFILE_CONTEXT_TOKEN` dedicada y requerida. Las pruebas rechazan una credencial vacía, errónea o la de otro servicio.
- Rediseño de Atleta conservado, con entrada al perfil. Flutter descarta el conversationId y respuestas pendientes al guardar preferencias.

El flujo completo verifica registro real T13, dos cuentas aisladas, edición por Gateway, conflictos de versión, selección de contexto, recomendaciones, revocación, reinicio de IA y rechazo de la sesión tras logout. Se capturó el HTTP recibido por el modelo simulado; no se configuró un proveedor externo.

## Preparación del entorno de despliegue

La verificación no modificó bases reales ni `.env.integration`. Para actualizar ese entorno: aplicar el esquema del perfil con su historial separado y `V2__conversation_profile_revision.sql` con las cuentas de migración, configurar el secreto dedicado en T03/T04 y reconstruir las imágenes. Los pasos y contratos están en [ATHLETE_PROFILE.md](../contracts/ATHLETE_PROFILE.md).

Las URLs de Flutter, hashes e identificadores existentes se conservaron. Las bases de prueba fueron desechables; sus contenedores, redes y procesos auxiliares se eliminaron. La imagen verificada `level-profile18-unified-training:test` queda disponible localmente.
