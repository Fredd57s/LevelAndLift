# Atleta y notificaciones T22

## Fuentes y navegación

La ficha de Atleta integra los contratos públicos existentes mediante el Gateway y la sesión Bearer:

| Función | Método y ruta | Servicio |
|---|---|---|
| Salud, nivel, XP, récords y fecha de recuperación | GET /api/player/stats | Gamificación T14 |
| Recuperación diaria | POST /api/player/recover | Gamificación T14 |
| Lectura/edición del perfil deportivo | GET/PUT /api/athlete/profile | Entrenamientos T18 |
| Catálogo, condiciones y fechas de logros | GET /api/player/achievements | Gamificación T19 |
| Bandeja | GET /api/notifications | Notificaciones T16 |
| Conteo global de pendientes | GET /api/notifications/unread-count | Notificaciones T16 |
| Marcar lectura persistida | PUT /api/notifications/{id}/read | Notificaciones T16 |
| Preferencias | GET/PUT /api/notifications/preferences | Notificaciones T16 |

La bandeja está en /athlete/notifications y las preferencias en /athlete/notifications/preferences. Ambas rutas requieren sesión. El acceso Avisos de Progreso abre esta misma bandeja; no mantiene una segunda vista con estado de lectura independiente.

Se conservan los editores y condiciones de T18/T19. Al volver del editor se vuelve a consultar el perfil y se muestran sus valores guardados. Los permisos de contexto de IA continúan siendo explícitos. Cambiar de cuenta descarta el borrador anterior y consulta los datos del nuevo dueño. Los accesos de cuenta visibles corresponden a funciones implementadas: perfil deportivo, historial, logros, bandeja, preferencias y cierre de sesión; no se añaden controles simulados de contraseña, correo o avatar sin contrato.

## Recuperación diaria

PlayerStats conserva lastRecoveryDate de la respuesta. Un campo presente con null significa que no se ha registrado recuperación; un campo ausente se considera estado desconocido, no disponibilidad confirmada.

La interfaz utiliza el día de America/Guayaquil (UTC−5), sin depender de la zona configurada en el teléfono. Habilita la recuperación si conoce el estado, HP es menor a 100 y la última recuperación es anterior al día actual o null. Durante el POST se bloquean dobles pulsaciones. Gamificación conserva la autoridad sobre disponibilidad y vencimiento del día: no se calcula HP ni se inventa una recuperación en Flutter.

Al confirmar el POST se representa el HP devuelto, con el límite de 100 y el estado diario actualizado. Una respuesta de stats anterior al POST no puede reemplazarlo. El mensaje comunica la salud confirmada, sin atribuir a la recuperación una diferencia calculada contra un snapshot posiblemente antiguo.

Ante un error o respuesta incierta se muestra el mensaje y se vuelve a consultar stats antes de permitir otro intento. Esto permite reconocer un POST que el servidor confirmó aunque su respuesta se haya perdido. No se reintenta automáticamente la recuperación. La precisión del indicador local depende del reloj del dispositivo; el servidor valida el día en todo caso.

## Bandeja y conteo

Lista y conteo tienen carga y error independientes. Un fallo inicial no se presenta como bandeja vacía ni cero no leídas. Tras una actualización fallida se conserva el último dato de esa cuenta con su aviso de error.

El endpoint existente devuelve hasta 100 avisos recientes. El conteo es global y puede ser mayor; no se calcula contando las filas visibles ni se ofrecen paginación o marcado masivo inexistentes en el contrato.

El marcado se confirma solo después del PUT exitoso. Un fallo mantiene el aviso sin leer y permite reintentar. El PUT confirmado prevalece sobre una lista anterior que termine tarde. El contador se invalida y vuelve a consultarse al servidor, en lugar de inferirse a partir de la lista limitada. Volver a abrir o actualizar la bandeja consulta el estado persistido. Al regresar a Atleta se actualiza el conteo.

Los avisos con actividad relacionada ofrecen acceso a las rutas existentes de historial, misiones, logros o progreso según su tipo. Los identificadores de notificación se codifican como segmentos de ruta; no se envía un ownerId desde Flutter.

## Preferencias de recordatorios

Se cargan y guardan todos los campos del contrato existente:

```json
{
  "missionAlerts": true,
  "recordAlerts": true,
  "levelAlerts": true,
  "stagnationAlerts": true,
  "remindersEnabled": true,
  "reminderTime": "08:00",
  "timeZone": "America/Guayaquil"
}
```

Se valida HH:mm entre 00:00 y 23:59. La zona es fija, como exige T16. El formulario permite cambiar alertas y recordatorios, conserva el borrador si falla el guardado y solicita confirmación antes de descartarlo al navegar. Solo muestra éxito después de la persistencia. Cambiar de cuenta borra el borrador y no aplica respuestas tardías de una cuenta anterior.

Son recordatorios de la bandeja dentro de la aplicación; T22 no añade notificaciones push del sistema operativo ni pide permisos para ello. T16 ajusta los recordatorios pendientes al guardar preferencias y los cancela al completar, cancelar, reprogramar o pausar la sesión.

## Aislamiento y despliegue

SportsDashboardProvider y NotificationsProvider vinculan los resultados a la cuenta activa y descartan operaciones antiguas incluso si el usuario cierra sesión mientras se procesa una lectura, recuperación o preferencia. Los formularios vuelven a comprobar la cuenta al recibir una confirmación de guardado.

T22 cambia Flutter y documentación. No agrega endpoints, migraciones ni secretos. Mantener los servicios anteriores desplegados en modo services y actualizar Flutter. No modifica API_BASE_URL, tokens ni archivos privados de configuración. Las migraciones existentes siguen siendo responsabilidad del despliegue de cada servicio; no se vuelve a aplicar V003 manualmente por esta tarea.
