# Trabajo en paralelo | Freddy y Edith

La rama de integración es `microservicios`. Cada issue se desarrolla en una rama propia y se integra mediante un pull request (PR) revisado por la otra persona. Al terminar las pruebas del sistema, abrir el PR de entrega desde `microservicios` hacia `main`.

## Responsabilidad de archivos

| Responsable | Rutas y coordinación |
|---|---|
| Freddy, #1–#12 | Gateway, Entrenamientos, IA, infraestructura de RabbitMQ, Compose raíz, .env.example y .gitignore general |
| Edith, #13–#24 | Autenticación, Gamificación, Progreso, Notificaciones, consumidores y README principal |
| Freddy en Flutter | features/quests, features/ai_chat, main.dart, app/app_router.dart, core/navigation, core/widgets y pubspec.yaml |
| Edith en Flutter | features/auth, features/rpg_engine, perfil, estadísticas y bandeja |
| Ambos | Cada responsable mantiene pruebas, Dockerfile y migraciones de su servicio. Acordar en el issue los cambios compartidos de contratos, core/network y backend original. |

En #18 Edith trabaja en el perfil deportivo de Entrenamientos. Acordar los archivos con Freddy antes de tocar #3. Para #5 y #17, Freddy define el broker y el mecanismo de publicación. Edith integra los productores de sus servicios y el consumo en sus módulos. Compartir primero los ejemplos de [eventos](EVENTS.md).

## Iniciar una tarea desde la raíz

Comprobar la rama y revisar los cambios locales. Guardar el trabajo propio antes de cambiar de rama. Una vez publicada la fase 0, ambos ejecutan:

```powershell
git status -sb
git switch microservicios
git pull --ff-only origin microservicios
```

Freddy crea su rama para [#1](https://github.com/Fredd57s/LevelAndLift/issues/1):

```powershell
git switch -c feature/01-api-gateway
git push -u origin feature/01-api-gateway
```

Edith crea su rama para [#13](https://github.com/Fredd57s/LevelAndLift/issues/13):

```powershell
git switch -c feature/13-auth-service
git push -u origin feature/13-auth-service
```

En la primera integración, Freddy prueba con la respuesta simulada de [validación](AUTHENTICATION.md) y Edith prueba el proveedor con el mismo ejemplo. En conjunto verifican registro, login, recurso protegido y logout.

## Revisar e integrar

1. Desde la rama de la tarea, ejecutar las pruebas del módulo. Seleccionar rutas específicas con `git add -- ruta`. Revisar `git diff --cached --stat` y `git diff --cached --check`.
2. Crear un commit con el número del issue, por ejemplo `git commit -m "feat: enrutar solicitudes del Gateway (#1)"`. Ejecutar `git push`.
3. En GitHub seleccionar **base: microservicios** y **compare: rama de la tarea**. Incluir «Relacionado con #1» o el número correspondiente, pruebas realizadas y cualquier cambio de contrato. Solicitar revisión cruzada.
4. Si la base avanzó, ejecutar `git fetch origin` y `git merge origin/microservicios` desde la rama de tarea con los cambios guardados. Resolver los archivos afectados entre ambos, repetir pruebas y subir la integración.
5. Tras fusionar y verificar los criterios de aceptación, cerrar el issue en GitHub. Actualizar la rama local de integración antes de comenzar el siguiente.

Los cambios de rutas, eventos o formatos deben incluir un ejemplo actualizado y la revisión de quien consume ese contrato. El [mapa de componentes](ARCHITECTURE.md) indica los responsables.
