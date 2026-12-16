# Level & Lift — Flutter

La versión actual incluye planificación de varias fechas/semanas, edición de sesiones, pausas, rachas por cumplimiento y sugerencias persistidas. Consultar `../project/FEATURES.md` para reglas, API y activación del backend. Tras actualizar, reiniciar el backend y ejecutar de nuevo Flutter.

## Inicio

1. Iniciar el backend y PostgreSQL según su README.
2. Ejecutar `flutter pub get`.
3. Ejecutar `flutter run --dart-define=API_BASE_URL=http://localhost:8080/api`.

En un emulador Android, usar `http://10.0.2.2:8080/api`. En un teléfono físico, indicar la dirección del equipo accesible desde su red. Usar HTTPS para despliegue; el HTTP local puede requerir configuración específica de la plataforma.

Crear una cuenta, iniciar sesión, abrir Misiones y utilizar + para definir la rutina y sus ejercicios. Registrar cada ejecución y completar la misión. El perfil siempre se consulta al servidor. La sesión vive en memoria: al reiniciar se debe entrar otra vez. El botón de salida revoca el token y borra el perfil local.

Las misiones y cuentas antiguas requieren revisar la compatibilidad indicada en el backend. El calendario permite programar las misiones. El perfil ofrece recuperación de HP y la pantalla Progreso y avisos contiene estancamiento, sugerencias disponibles y notificaciones internas. No hay persistencia offline, recuperación de contraseña por correo ni sincronización en segundo plano. Consultar el README del backend para las reglas y la configuración opcional de IA.

## Verificación

`flutter analyze` y `flutter test`. La compilación/análisis no sustituye las pruebas con el backend y una base de datos de prueba.


## Navegación compartida

`core/widgets/custom_nav_bar.dart` conserva el diseño flotante y dirige a Inicio (0), Misiones (1), Progreso (2) y Atleta (3). Las rutas se declaran en `core/navigation/app_routes.dart` y se resuelven en `app/app_router.dart`, que verifica la sesión.

La barra aparece en las pantallas autenticadas, incluida creación e historial. El login no muestra navegación privada. Cambiar de sección sustituye la pila; volver dentro de un formulario conserva el flujo de origen. En creación se pide confirmar los cambios sin guardar y se bloquea salir mientras se está enviando. Atleta contiene perfil, historial y cierre de sesión.


## Prueba con telefono conectado por USB

Si existe un JDK JBR 21 completo en `%USERPROFILE%/.jdks`, el script lo selecciona para Gradle y utiliza el almacén de certificados de Windows. Estos ajustes solo duran durante la ejecución del script; no deshabilitan HTTPS ni cambian la configuración global de Java.

Mantener Spring Boot ejecutandose en el puerto 8080 y el telefono conectado y autorizado. Desde esta carpeta ejecutar:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\iniciar_android_usb.ps1
```

El comando comprueba el backend, prepara `adb reverse tcp:8080 tcp:8080` y arranca Flutter apuntando a `http://127.0.0.1:8080/api`. Se debe ejecutar de nuevo tras reconectar el cable o reiniciar adb: el puente USB es temporal. `-ExecutionPolicy Bypass` se aplica solo a ese proceso; no modifica la politica del equipo. Para preparar solo el puente, anadir `-PrepareOnly`. Con varios dispositivos, indicar `-DeviceId`.
