import asyncio
import math
from dataclasses import asdict
from uuid import UUID

import httpx

from ..core.models import Message, ServiceError


class Auth:
    def __init__(self, client: httpx.AsyncClient, url: str):
        self.client = client
        self.url = url

    async def owner(self, token: str) -> UUID:
        try:
            async with asyncio.timeout(3):
                response = await self.client.get(
                    f"{self.url}/internal/auth/validate", headers={"Authorization": token}
                )
                if response.status_code == 401:
                    raise ServiceError(401, "Sesión requerida o expirada")
                response.raise_for_status()
                identity = response.json()
                if not isinstance(identity.get("username"), str) or not identity["username"].strip():
                    raise ValueError("Identidad incompleta")
                return UUID(identity["userId"])
        except (httpx.HTTPError, TimeoutError, ValueError, TypeError, AttributeError, KeyError):
            raise ServiceError(503, "Autenticación temporalmente indisponible") from None


class Ollama:
    def __init__(self, client: httpx.AsyncClient, url: str, model: str):
        self.client = client
        self.url = url
        self.model = model
        self.slot = asyncio.Lock()

    async def available(self) -> bool:
        try:
            async with asyncio.timeout(2):
                response = await self.client.get(f"{self.url}/api/tags")
                response.raise_for_status()
                return any(model["name"] == self.model for model in response.json()["models"])
        except (httpx.HTTPError, TimeoutError, ValueError, TypeError, KeyError):
            return False

    async def generate(self, messages: list[Message], timeout: float) -> str:
        if self.slot.locked():
            raise ServiceError(429, "Ollama está atendiendo otra solicitud. Intenta de nuevo")
        async with self.slot:
            try:
                async with asyncio.timeout(timeout):
                    response = await self.client.post(f"{self.url}/api/chat", timeout=timeout, json={
                        "model": self.model,
                        "messages": [asdict(message) for message in messages],
                        "stream": False,
                        "options": {"temperature": 0.3, "num_ctx": 4096, "num_predict": 360},
                    })
                    response.raise_for_status()
                    payload = response.json()
                    content = payload["message"]["content"].strip()
                    if payload["done"] is not True or not content or len(content) > 4000 or "\0" in content:
                        raise ValueError("Respuesta inválida")
                    return content
            except (httpx.HTTPError, TimeoutError, ValueError, AttributeError, TypeError, KeyError):
                raise ServiceError(503, "Ollama no respondió a tiempo o devolvió una respuesta inválida") from None


class Context:
    def __init__(self, client: httpx.AsyncClient, training: str, progress: str,
                 service_token: str):
        self.client = client
        self.training = training
        self.progress = progress
        self.service_token = service_token

    async def _read(self, url: str, headers: dict[str, str], kind: type):
        try:
            async with asyncio.timeout(2.5):
                response = await self.client.get(url, headers=headers)
                if response.status_code == 401 and "Authorization" in headers:
                    raise ServiceError(401, "Sesión requerida o expirada")
                response.raise_for_status()
                data = response.json()
                if not isinstance(data, kind):
                    raise ValueError("Formato inválido")
                return data
        except (httpx.HTTPError, TimeoutError, ValueError):
            raise ServiceError(503, "Contexto deportivo temporalmente indisponible") from None

    async def load(self, owner: UUID, token: str, quest_id: str | None,
                   exercise: str | None) -> dict:
        rows = await self._read(f"{self.training}/api/quests", {"Authorization": token}, list)
        owned = [row for row in rows if isinstance(row, dict) and row.get("ownerId") == str(owner)]
        saved = [row for row in owned if row.get("questId") == quest_id] if quest_id else []
        if quest_id and not saved:
            raise ServiceError(404, "Misión no encontrada")

        recent = sorted(
            (row for row in owned if row.get("status") == "COMPLETED"),
            key=lambda row: str(row.get("completedAt") or ""), reverse=True
        )[:5]
        if not saved:
            planned = sorted(
                (row for row in owned if row.get("status") in {"PENDING", "IN_PROGRESS"}
                 and isinstance(row.get("scheduledDate"), str)),
                key=lambda row: row["scheduledDate"]
            )
            saved = planned[:1]
        selected = saved + [row for row in recent if row not in saved]
        if not selected and not exercise:
            raise ServiceError(400, "Crea una rutina para obtener una sugerencia contextual")

        try:
            if not self.service_token:
                raise ServiceError(503, "Contexto de Progreso sin configurar")
            metrics = await self._read(f"{self.progress}/internal/progress/metrics/{owner}",
                                       {"X-Service-Token": self.service_token}, dict)
            if metrics.get("userId") != str(owner):
                raise ServiceError(503, "Progreso devolvió un usuario distinto")
        except ServiceError as error:
            if exercise or error.status == 401:
                raise
            metrics = {}
        names = metrics.get("stagnatedExercises")
        if exercise and (not isinstance(names, list) or exercise not in names):
            raise ServiceError(400, "No hay estancamiento verificado para ese ejercicio")

        compliance = metrics.get("compliance")
        counters = ("currentDays", "currentWeeks", "completedDaysThisWeek", "plannedDaysThisWeek")
        summary = {key: compliance[key] for key in counters
                   if isinstance(compliance, dict) and type(compliance.get(key)) is int}
        return {"sessions": [self._project(row) for row in selected],
                "compliance": summary, "stagnatedExercise": exercise}

    @staticmethod
    def _project(row: dict) -> dict:
        fields = ("targetSets", "targetReps", "targetWeightKg", "completedSets",
                  "completedReps", "completedWeightKg")
        values = []
        exercises = row.get("exercises")
        for exercise in exercises[:12] if isinstance(exercises, list) else []:
            if not isinstance(exercise, dict) or not isinstance(exercise.get("name"), str):
                continue
            measures = {key: exercise[key] for key in fields
                        if type(exercise.get(key)) in (int, float)
                        and 0 <= exercise[key] <= 2000 and math.isfinite(exercise[key])}
            values.append({"name": exercise["name"][:120], **measures})
        return {"exercises": values}
