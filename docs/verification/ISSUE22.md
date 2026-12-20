# Verificación T22 · Perfil y notificaciones

Rama: feature/22-perfil-notificaciones. Creada desde T21, base c101407, con la copia de trabajo limpia. Cambios locales sin commit ni push.

## Implementación

- Ficha de Atleta con recuperación diaria, estado y mensajes; valores confirmados por Gamificación y protección frente a respuestas antiguas de stats.
- Resumen y edición del perfil deportivo, conservando el consentimiento y las validaciones de T18; consulta de logros de T19.
- Bandeja protegida y compartida desde Atleta/Progreso, conteo global, lectura persistida y errores independientes.
- Preferencias completas de alertas y recordatorios; validación de hora, borrador conservado tras fallo y confirmación de descarte.
- Limpieza por cuenta, descarte de operaciones tardías y recarga de formularios al cambiar de dueño. Opciones visibles de cuenta funcionales, sin marcadores nuevos.

## Resultados

| Comprobación | Resultado |
|---|---|
| Flutter, suite completa | 71 aprobadas, incluidas 17 nuevas de T22 |
| Flutter, análisis estático | Sin observaciones |
| Android | APK debug compilado correctamente: frontend/build/app/outputs/flutter-apk/app-debug.apk |
| Notificaciones, pruebas unitarias | 49 aprobadas |
| Notificaciones, integración | 14 aprobadas con PostgreSQL/RabbitMQ, T13, T14, T15 y Gateway reales |
| Progreso, regresión unitaria | 59 aprobadas |
| Autenticación, Maven | 11 aprobadas |
| Gamificación, Maven | 25 aprobadas |
| Gateway, Maven | 5 aprobadas |
| Notificaciones, CLI de migraciones y Compose | Verificados con recursos desechables; sin migraciones nuevas |

Total: 234 pruebas aprobadas, sin contar dos veces los módulos que el verificador ejecuta como dependencias. La suite de integración usa simuladores para los contratos de Entrenamientos y sugerencias de IA. Las pruebas Flutter usan adaptadores simulados y un transporte HTTP de referencia persistente entre instancias; no sustituyen una prueba manual en el teléfono contra un despliegue completo.

El verificador de Notificaciones se ejecutó con -SkipImage porque T22 no modifica su servicio ni Dockerfile. No se modificaron bases reales, secretos ni direcciones de conexión. Los recursos de prueba son desechables y se limpian por sus etiquetas propias.

## Casos de aceptación

- Recuperación disponible, salud al máximo, recuperación ya usada y límite del día a las 05:00 UTC. Respuesta ausente de lastRecoveryDate se interpreta como desconocida. Un POST incierto consulta stats; no se repite automáticamente.
- HP confirmado y límite de 100; doble pulsación, cierre de sesión/cambio de cuenta con POST pendiente y respuesta antigua de stats.
- Conteo de 105 no leídas con solo 100 visibles; PUT confirmado, fallo de lectura sin cambio visual falso, nueva instancia consultando lectura persistida y carrera con un GET antiguo.
- Cambio de cuenta con marcado y guardado pendientes, sin aplicar sus resultados a la cuenta nueva.
- Hora inválida sin PUT, fallo al guardar conservando campos, relectura de preferencias persistidas y confirmación para descartar cambios.
- Perfil deportivo editado desde Atleta y valores guardados visibles al volver; borradores de perfil/preferencias descartados al cambiar de cuenta.
- Rutas de bandeja y preferencias protegidas por el router real; estados de error independientes de Progreso y Avisos.

## Reproducción

En frontend:

```powershell
flutter test
flutter analyze
flutter build apk --debug --no-pub
```

Desde el repositorio con Java 21, Maven, Python, Node y Docker Desktop Linux:

```powershell
.\backend\services\notification-service\scripts\verify.ps1 -SkipImage
```

## Despliegue y límites

Actualizar Flutter con los servicios anteriores disponibles a través del Gateway en modo services. T22 no añade endpoints ni migraciones. Los recordatorios pertenecen a la bandeja interna, sin push del sistema operativo. La bandeja respeta el límite de 100 avisos del endpoint actual y muestra el conteo global real.

[Contrato y comportamiento detallados](../contracts/ATHLETE_NOTIFICATIONS.md).

El APK se compiló sin instalarlo en ningún teléfono y conservando la configuración de conexión del proyecto. Para la descarga de dependencias se usó el almacén de certificados públicos confiables de Windows mediante variables del proceso de compilación; no se desactivó TLS ni se modificaron archivos de Gradle.
