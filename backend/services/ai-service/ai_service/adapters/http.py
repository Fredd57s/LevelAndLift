import asyncio
import math
from dataclasses import asdict
from uuid import UUID

import httpx

from ..core.models import Message, ServiceError, ProfileContext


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

    async def generate(self, messages: list[Message], timeout: float, *, schema: dict | None = None) -> str:
        if self.slot.locked():
            raise ServiceError(429, "Ollama está atendiendo otra solicitud. Intenta de nuevo")
        async with self.slot:
            try:
                async with asyncio.timeout(timeout):
                    request = {
                        "model": self.model,
                        "messages": [asdict(message) for message in messages],
                        "stream": False,
                        "options": {"temperature": 0.3, "num_ctx": 4096, "num_predict": 360},
                    }
                    if schema is not None:
                        request["format"] = schema
                        request["options"] = {"temperature": 0, "num_ctx": 4096, "num_predict": 640}
                    response = await self.client.post(f"{self.url}/api/chat", timeout=timeout, json=request)
                    response.raise_for_status()
                    payload = response.json()
                    content = payload["message"]["content"].strip()
                    if payload["done"] is not True or not content or len(content) > 4000 or "\0" in content:
                        raise ValueError("Respuesta inválida")
                    if schema is not None and payload.get("done_reason") == "length":
                        raise ValueError("Borrador incompleto")
                    return content
            except (httpx.HTTPError, TimeoutError, ValueError, AttributeError, TypeError, KeyError):
                raise ServiceError(503, "Ollama no respondió a tiempo o devolvió una respuesta inválida") from None


class Context:
    def __init__(self, client: httpx.AsyncClient, training: str, progress: str,
                 service_token: str, profile_token: str = ""):
        self.client = client
        self.training = training
        self.progress = progress
        self.service_token = service_token
        self.profile_token = profile_token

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

    async def approved_profile(self, owner: UUID) -> ProfileContext:
        if not self.profile_token:
            raise ServiceError(503, "Contexto de perfil sin configurar")
        envelope = await self._read(
            f"{self.training}/internal/training/profile-context/{owner}",
            {"X-Service-Token": self.profile_token}, dict,
        )
        revision, values = envelope.get("revision"), envelope.get("context")
        if type(revision) is not int or revision < 0 or not isinstance(values, dict):
            raise ServiceError(503, "Contexto de perfil inválido")
        # Independent allowlist at the model boundary, including separately authorized notes.
        choices = {
            "goal": {"GENERAL_FITNESS", "STRENGTH", "MUSCLE_GAIN", "ENDURANCE", "MOBILITY"},
            "experience": {"BEGINNER", "INTERMEDIATE", "ADVANCED"},
            "equipment": {"BODYWEIGHT", "DUMBBELLS", "BARBELL", "RESISTANCE_BANDS", "MACHINES", "KETTLEBELL", "BENCH", "PULL_UP_BAR"},
            "trainingAdaptations": {"LOW_IMPACT", "SEATED", "LIMITED_RANGE", "NO_ADDED_LOAD", "MORE_REST", "OTHER_ADAPTATION"},
        }
        clean = {}
        for key in ("goal", "experience"):
            if key in values:
                value = values[key]
                if not isinstance(value, str) or value not in choices[key]:
                    raise ServiceError(503, "Contexto de perfil inválido")
                clean[key] = value
        if "availableDays" in values:
            days = values["availableDays"]
            if not isinstance(days, list) or len(days) > 7 or any(type(d) is not int or not 1 <= d <= 7 for d in days) or len(set(days)) != len(days):
                raise ServiceError(503, "Contexto de perfil inválido")
            clean["availableDays"] = days
        if "minutesPerSession" in values:
            minutes = values["minutesPerSession"]
            if type(minutes) is not int or not 10 <= minutes <= 180:
                raise ServiceError(503, "Contexto de perfil inválido")
            clean["minutesPerSession"] = minutes
        for key in ("equipment", "trainingAdaptations"):
            if key in values:
                items = values[key]
                if (not isinstance(items, list) or len(items) > len(choices[key])
                        or any(not isinstance(item, str) or item not in choices[key] for item in items)
                        or len(set(items)) != len(items)):
                    raise ServiceError(503, "Contexto de perfil inválido")
                clean[key] = items
        if "trainingAdaptationNotes" in values:
            notes = values["trainingAdaptationNotes"]
            if (not isinstance(notes, str) or not notes.strip() or len(notes) > 1000
                    or any((ord(char) < 32 and char not in "\n\r\t")
                           or 127 <= ord(char) <= 159 or 0xD800 <= ord(char) <= 0xDFFF for char in notes)):
                raise ServiceError(503, "Contexto de perfil inválido")
            clean["trainingAdaptationNotes"] = notes
        return ProfileContext(revision, clean)

    async def public_catalog(self, token: str) -> list:
        return await self._read(
            f"{self.training}/api/exercises?publicOnly=true", {"Authorization": token}, list
        )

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
        profile = await self.approved_profile(owner)
        return {"sportsProfile": profile.values, "sessions": [self._project(row) for row in selected],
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
            item = {"name": exercise["name"][:120], **measures}
            catalog_id = exercise.get("catalogId")
            if isinstance(catalog_id, str) and len(catalog_id) == 36:
                try:
                    item["catalogId"] = str(UUID(catalog_id))
                except ValueError:
                    pass
            values.append(item)
        return {"exercises": values}
