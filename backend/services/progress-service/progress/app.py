from contextlib import asynccontextmanager
from datetime import datetime, timezone
import hmac
import logging
import psycopg2
from psycopg2.pool import PoolError
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from progress.core.model import Failure, uid
from progress.core.service import ProgressService
from progress.core.analytics import AnalyticsService, AnalyticsQuery
from progress.adapters.config import Settings
from progress.adapters.database import Database, migrate
from progress.adapters.remote import Remote
from progress.adapters.workers import Workers

LOG = logging.getLogger(__name__)

def create_app(settings=None):
    settings = settings or Settings.load()
    database = Database(settings.database_url)
    remote = Remote(settings)
    clock = lambda: datetime.now(timezone.utc)
    service = ProgressService(database.uow, remote, clock)
    analytics = AnalyticsService(database.history, clock)
    workers = Workers(settings, database, service, clock)

    @asynccontextmanager
    async def lifespan(app):
        if settings.run_migrations:
            migrate(settings.migration_url)
        database.open()
        workers.start()
        try:
            yield
        finally:
            workers.close()
            remote.close()
            database.close()

    app = FastAPI(title="Level&Lift Progreso", lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
    app.state.database, app.state.service, app.state.remote = database, service, remote

    @app.exception_handler(Failure)
    async def failure(request, error):
        return JSONResponse({"message": str(error)}, status_code=error.status)

    @app.exception_handler(RequestValidationError)
    async def invalid(request, error):
        return JSONResponse({"message": "Solicitud inválida"}, status_code=400)

    async def unavailable(request, error):
        return JSONResponse({"message": "Progreso temporalmente no disponible"}, status_code=503)
    app.add_exception_handler(psycopg2.Error, unavailable)
    app.add_exception_handler(PoolError, unavailable)

    def user(request):
        headers = request.headers.getlist("authorization")
        if len(headers) != 1:
            raise Failure(401, "Sesión requerida o expirada")
        return remote.validate(headers[0])

    def internal(request):
        if not settings.secret:
            raise Failure(503, "Configura el contrato interno de servicios")
        headers = request.headers.getlist("x-service-token")
        if len(headers) != 1 or not hmac.compare_digest(headers[0].encode(), settings.secret.encode()):
            raise Failure(403, "Acceso interno requerido")

    @app.get("/health")
    def health():
        database.health()
        return {"status": "UP"}

    @app.get("/api/progression")
    def overview(request: Request):
        owner = user(request)
        result = service.metrics(owner)
        try:
            suggestions = remote.recent(owner)
            with database.uow(owner) as repo:
                repo.cache_suggestions(suggestions)
            available = True
        except Failure:
            with database.uow(owner) as repo:
                suggestions = repo.cached_suggestions()
            available = False
        return {**result, "suggestions": suggestions, "aiAvailable": available}

    @app.get("/api/progression/analytics")
    def exercise_analytics(request: Request, start: str, end: str, groupBy: str = "week",
                           exercise: str | None = None, catalogId: str | None = None,
                           limit: int = 50, offset: int = 0):
        owner = user(request)
        query = AnalyticsQuery.parse(start, end, groupBy, exercise, catalogId, limit, offset)
        return JSONResponse(analytics.read(owner, query), headers={"Cache-Control": "no-store"})

    @app.get("/internal/progress/compliance/{user_id}")
    def projection(user_id: str, request: Request):
        internal(request)
        result = service.metrics(uid(user_id))
        return {k: result[k] for k in ("userId", "revision", "compliance")}

    @app.get("/internal/progress/metrics/{user_id}")
    def metrics(user_id: str, request: Request):
        internal(request)
        return service.metrics(uid(user_id))

    return app
