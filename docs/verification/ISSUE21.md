# Verificación T21 · Inicio y Progreso

Rama: feature/21-mejoras-interfaz. Cambios locales sin commit ni push.

## Implementación

- Panel compartido con fuentes independientes de Entrenamientos, Progreso, Gamificación y recompensas a través del Gateway.
- Rachas y objetivo de días semanales desde T15; calendario de sesiones desde T03; XP/HP/nivel desde T14.
- Estado de pausa y recarga después de pausar/reanudar o completar una sesión, con comprobaciones acotadas para el procesamiento por eventos.
- Comparativas e historial por ejercicio reutilizan la pantalla y los filtros de T20.
- Carga, ausencia, error y datos antiguos explícitos por sección. Limpieza por cuenta y descarte de respuestas obsoletas.
- GET /api/player/rewards consulta reservas propias sin escrituras, con puertos/adaptadores, sesión T13 y Cache-Control: no-store.

## Pruebas ejecutadas

| Comprobación | Resultado |
|---|---|
| Flutter, suite completa | 54 aprobadas, incluidas 11 nuevas de T21 |
| Flutter, análisis estático | Sin observaciones |
| Android | APK debug compilado: frontend/build/app/outputs/flutter-apk/app-debug.apk |
| Autenticación | 11 aprobadas |
| Gateway | 5 aprobadas |
| Gamificación, pruebas unitarias | 25 aprobadas |
| Gamificación, integración | 19 aprobadas, incluida la consulta de pendientes por dueño y sus transiciones |
| Docker de Gamificación | Imagen construida y arrancada con UID 10001 y rol PostgreSQL limitado a DML |
| Compose y migraciones existentes | Configuración válida y perfil de migración verificado; ninguna migración nueva |

Total: 114 pruebas aprobadas. Las pruebas Flutter usan adaptadores simulados; la suite de integración usa PostgreSQL/RabbitMQ, Autenticación y Gateway reales y simuladores de los contratos de Progreso/Entrenamientos. No sustituye una prueba manual en el teléfono contra un despliegue completo. El APK se compiló con la configuración de conexión existente, sin instalarlo en ningún dispositivo.

El caso de cierre pulsa Completar misión, comprueba la recarga compartida y muestra Recompensas en proceso; una consulta posterior muestra XP actualizado y ningún pendiente. El caso de pausa/reanudación confirma tanto las pausas de Progreso como el estado de las sesiones de Entrenamientos. Los casos previos verifican a 320 px las pantallas de Inicio y Progreso. Los filtros y correspondencia del historial/gráfico siguen cubiertos por las pruebas de T20.

## Reproducción

En frontend:

```powershell
flutter test
flutter analyze
flutter build apk --debug --no-pub
```

Desde el repositorio con Java 21, Maven y Docker Desktop Linux:

```powershell
.\backend\services\gamification-service\scripts\verify.ps1
```

El verificador crea y limpia recursos Docker propios con credenciales efímeras. No se modificaron bases reales ni archivos privados de configuración. API_BASE_URL y tokens permanecen intactos.

## Integración

Actualizar Gamificación, Gateway y Flutter. T21 no exige migraciones nuevas ni cambios de contratos de eventos. Se documenta el contrato HTTP adicional en [SPORTS_DASHBOARD.md](../contracts/SPORTS_DASHBOARD.md). Mantener aplicadas las migraciones previas de los servicios, incluida V003 de T20 antes de usar las estadísticas avanzadas.

La compilación Android necesitó el almacén de certificados públicos de confianza del sistema para descargar dependencias mediante TLS. Se indicó únicamente al proceso de compilación; no se cambiaron Gradle, certificados del sistema ni archivos de configuración del repositorio, y no se desactivó la validación TLS.
