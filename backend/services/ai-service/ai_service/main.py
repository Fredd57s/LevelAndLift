import asyncio
import hmac
import os
import re
from contextlib import asynccontextmanager
from datetime import datetime
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo

import httpx
from fastapi import Depends, FastAPI, Header, Query, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field, StringConstraints

from .adapters.http import Auth, Context, Ollama
from .adapters.postgres import Postgres
from .core.models import Message, ServiceError
from .core.service import AiService
from .core.routine_drafts import RoutineDraftRequest, RoutineDraftService

MODEL = "qwen3:4b-instruct-2507-q4_K_M"
Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=4000, pattern=r"^[^\x00]+$")]
Label = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120, pattern=r"^[^\x00]+$")]


class ChatEntry(BaseModel):
    role: str
    content: Text


class ChatRequest(BaseModel):
    messages: Annotated[list[ChatEntry], Field(min_length=1, max_length=11)]
    conversationId: UUID | None = None


class RecommendationRequest(BaseModel):
    questId: Annotated[str, StringConstraints(strip_whitespace=True, max_length=255)] | None = None
    exercise: Label | None = None


def _url(name, default):
    return os.environ.get(name, default).rstrip("/")


@asynccontextmanager
async def lifespan(app):
    async with httpx.AsyncClient(trust_env=False) as client:
        store = Postgres(os.environ.get("AI_DATABASE_URL", ""))
        generator = Ollama(client, _url("OLLAMA_BASE_URL", "http://127.0.0.1:11434"),
                           os.environ.get("OLLAMA_MODEL", MODEL))
        service_token = os.environ.get("AI_INTERNAL_TOKEN", "")
        app.state.service_token = service_token
        context = Context(client, _url("TRAINING_URL", "http://training-service:8082"),
                          _url("PROGRESS_URL", "http://progress-service:8084"), service_token, os.environ.get("TRAINING_PROFILE_CONTEXT_TOKEN", ""))
        zone = ZoneInfo(os.environ.get("APP_TIME_ZONE", "America/Guayaquil"))
        timeout = float(os.environ.get("OLLAMA_TIMEOUT_SECONDS", "90"))
        if not 0 < timeout <= 90:
            raise ValueError("OLLAMA_TIMEOUT_SECONDS debe estar entre 0 y 90")
        app.state.auth = Auth(client, _url("AUTH_URL", "http://auth-service:8081"))
        app.state.service = AiService(store, context, generator, lambda: datetime.now(zone),
                                      timeout, min(timeout, 22))
        app.state.routine_drafts = RoutineDraftService(context, generator, timeout)
        yield


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)


@app.exception_handler(ServiceError)
async def handle_error(_request, error: ServiceError):
    return JSONResponse(status_code=error.status, content={"message": str(error)})


@app.exception_handler(RequestValidationError)
async def invalid(_request, _error):
    return JSONResponse(status_code=400, content={"message": "Datos de IA inválidos"})


async def identity(request: Request, authorization: Annotated[list[str] | None, Header()] = None):
    if not authorization or len(authorization) != 1 or not re.fullmatch(r"Bearer [^,\s]+", authorization[0]):
        raise ServiceError(401, "Sesión requerida o expirada")
    token = authorization[0]
    owner = await request.app.state.auth.owner(token)
    return owner, token


Identity = Annotated[tuple[UUID, str], Depends(identity)]


@app.get("/health")
async def health(request: Request):
    service = request.app.state.service
    try:
        async with asyncio.timeout(3):
            await service.store.ready()
            await service.context.approved_profile(UUID(int=0))
            if await service.generator.available():
                return {"status": "UP"}
    except (ServiceError, TimeoutError):
        pass
    return JSONResponse(status_code=503, content={"status": "DOWN", "message": "IA temporalmente indisponible"})


@app.post("/api/ai/chat")
async def chat(request: Request, body: ChatRequest, user: Identity):
    answer, id_ = await request.app.state.service.chat(
        user[0], [Message(item.role, item.content) for item in body.messages], body.conversationId
    )
    return {"answer": answer, "conversationId": id_}


@app.post("/api/ai/routine-draft")
async def routine_draft(request: Request, body: RoutineDraftRequest, user: Identity):
    return await request.app.state.routine_drafts.generate(*user, body)


@app.get("/api/ai/conversations")
async def conversations(request: Request, user: Identity,
                        limit: Annotated[int, Query(ge=1, le=50)] = 20,
                        offset: Annotated[int, Query(ge=0)] = 0):
    rows = await request.app.state.service.store.conversations(user[0], limit, offset)
    return [{"id": row["id"], "title": row["title"], "createdAt": row["created_at"],
             "updatedAt": row["updated_at"]} for row in rows]


@app.get("/api/ai/conversations/{id_}")
async def conversation(id_: UUID, request: Request, user: Identity):
    item = await request.app.state.service.get_conversation(user[0], id_)
    return {"id": item.id, "title": item.title, "messages": item.messages,
            "createdAt": item.created_at, "updatedAt": item.updated_at}


@app.delete("/api/ai/conversations/{id_}", status_code=204)
async def delete(id_: UUID, request: Request, user: Identity):
    await request.app.state.service.delete_conversation(user[0], id_)
    return Response(status_code=204)


def _suggestion(item):
    return {"id": item.id, "ownerId": item.owner_id, "questId": item.quest_id,
            "fingerprint": item.fingerprint, "title": item.title,
            "recommendation": item.recommendation, "createdAt": item.created_at}


@app.post("/api/progression/recommendation")
async def recommendation(request: Request, user: Identity, body: RecommendationRequest | None = None):
    selection = body or RecommendationRequest()
    result = await request.app.state.service.recommend(
        *user, selection.questId or None, selection.exercise
    )
    return _suggestion(result)


@app.get("/internal/ai/suggestions")
async def suggestions(request: Request, user: Identity):
    items = await request.app.state.service.store.recent_suggestions(user[0])
    return [_suggestion(item) for item in items]


@app.get("/internal/ai/suggestions/{user_id}")
async def suggestions_for_progress(
    user_id: UUID, request: Request, x_service_token: Annotated[list[str] | None, Header()] = None,
):
    expected = request.app.state.service_token
    if not expected or not x_service_token or len(x_service_token) != 1 or not hmac.compare_digest(
        expected.encode(), x_service_token[0].encode()
    ):
        raise ServiceError(401, "Servicio sin autorización")
    items = await request.app.state.service.store.recent_suggestions(user_id)
    return [_suggestion(item) for item in items]
