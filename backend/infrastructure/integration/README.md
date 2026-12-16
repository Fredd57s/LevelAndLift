# Pruebas locales de integración

La rama local reúne los issues #1–#4 y #13–#15. El proyecto de Compose levelandlift-integracion publica el Gateway solo en 127.0.0.1:18080. La configuración privada está en .env.integration. El entorno usa cinco bases PostgreSQL nuevas con roles separados y un broker propio. Cada volumen pertenece a este proyecto de Compose.

Desde la raíz del repositorio, con Docker Desktop y Ollama activos:

```powershell
.\backend\infrastructure\integration\local.ps1 Status
.\backend\infrastructure\integration\local.ps1 Start
.\backend\infrastructure\integration\local.ps1 Stop
```

Start usa las imágenes ya compiladas y Stop conserva sus datos. El modelo es qwen3:4b-instruct-2507-q4_K_M. Para una prueba desde Android por USB, redirigir el puerto del teléfono al Gateway de integración:

```powershell
adb reverse tcp:8080 tcp:18080
Set-Location frontend
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080/api
```

Registrar una cuenta de prueba en el entorno local. Las cuentas y los datos históricos de Neon quedan en su entorno. Para Flutter ejecutado en Windows, usar http://127.0.0.1:18080/api como API_BASE_URL.

Desde la raíz, `.\backend\infrastructure\integration\smoke.ps1` crea una cuenta y misiones locales para verificar registro, planificación, pausa, cierre, Progreso, recompensas, chat y cierre de sesión. Añadir `-SkipOllama` para probar solo los flujos de entrenamiento.

## Integración de los contratos

Entrenamientos autoriza el cierre mediante el contrato de Gamificación con X-Service-Token y el userId autenticado. Expone lecturas internas de proyección y de liquidación para reconciliar revisiones y recompensas. IA y Progreso intercambian métricas y sugerencias por usuario con ese mismo secreto interno. Las rutas internas quedan fuera del Gateway.

training-outbox-local solo se usa en este entorno hasta integrar #5. Lee los eventos existentes de Entrenamientos, publica con confirmación de RabbitMQ y marca el registro después de confirmar el envío. Si vuelve a enviar un evento tras una interrupción, conserva su identificador para que el consumidor lo deduplique. El worker histórico de incumplimientos queda desactivado porque Entrenamientos aún carece de una lectura que confirme el cierre irreversible del día. Notificaciones se incorpora con el #16.
