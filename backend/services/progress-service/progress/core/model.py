from __future__ import annotations
from dataclasses import dataclass, field, asdict
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo
from typing import Any
import hashlib
import json
import math
from uuid import UUID, uuid5, NAMESPACE_URL

ZONE = ZoneInfo("America/Guayaquil")
STATUSES = {"PENDING", "IN_PROGRESS", "PARTIAL", "FAILED", "COMPLETED", "PAUSED", "CANCELLED"}
NEUTRAL = {"PAUSED", "CANCELLED"}

class Failure(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status

def uid(value: Any) -> str:
    try:
        if not isinstance(value, str) or str(UUID(value)).lower() != value.lower():
            raise ValueError()
        return value
    except (ValueError, TypeError, AttributeError):
        raise Failure(400, "Identificador UUID inválido") from None

def instant(value: Any) -> datetime:
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            raise ValueError()
        return parsed.astimezone(timezone.utc)
    except (TypeError, ValueError, AttributeError):
        raise Failure(400, "Instante UTC inválido") from None

def day(value: Any) -> date:
    try:
        parsed = date.fromisoformat(value)
        if parsed.isoformat() != value:
            raise ValueError()
        return parsed
    except (TypeError, ValueError):
        raise Failure(400, "Fecha local inválida") from None

def integer(value: Any, minimum=0, maximum=2**31-1) -> int:
    if type(value) is not int or not minimum <= value <= maximum:
        raise Failure(400, "Entero fuera de rango")
    return value

def canonical(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)

def fingerprint(value: Any) -> str:
    return hashlib.sha256(canonical(value).encode("utf-8")).hexdigest()

def stable(key: str) -> str:
    return str(uuid5(NAMESPACE_URL, "levelandlift:" + key))

def monday(value: date) -> date:
    return value - timedelta(days=value.weekday())

@dataclass(frozen=True)
class Exercise:
    name: str
    sets: int
    reps: int
    weight_kg: float
    eligible: bool = True
    catalog_id: str | None = None

    @classmethod
    def parse(cls, value: dict, partial=False):
        if not isinstance(value, dict):
            raise Failure(400, "Ejercicio inválido")
        name = value.get("name")
        if not isinstance(name, str) or not name.strip() or len(name.strip()) > 200:
            raise Failure(400, "Nombre de ejercicio inválido")
        sets = integer(value.get("sets"), 0, 100)
        reps = integer(value.get("reps"), 0, 1000)
        weight = value.get("weightKg")
        if type(weight) not in (int, float) or not math.isfinite(weight) or not 0 <= weight <= 2000:
            raise Failure(400, "Carga inválida")
        if "targetSets" in value:
            eligible = sets >= integer(value["targetSets"], 1, 100)
        elif "eligibleForRecord" in value:
            eligible = value["eligibleForRecord"]
            if type(eligible) is not bool:
                raise Failure(400, "Elegibilidad inválida")
        elif partial:
            raise Failure(400, "Cierre parcial requiere elegibilidad por ejercicio")
        else:
            eligible = sets > 0
        catalog_id = value.get("catalogId")
        return cls(name.strip().lower(), sets, reps, float(weight), eligible,
                   uid(catalog_id) if catalog_id is not None else None)

    def wire(self):
        result = {"name": self.name, "sets": self.sets, "reps": self.reps,
                  "weightKg": self.weight_kg, "eligibleForRecord": self.eligible}
        if self.catalog_id is not None:
            result["catalogId"] = self.catalog_id
        return result

    @property
    def metric(self):
        return "VOLUME" if self.weight_kg > 0 else "REPETITIONS"

    @property
    def value(self):
        return self.sets * self.reps * (self.weight_kg if self.weight_kg > 0 else 1)

@dataclass(frozen=True)
class Session:
    quest_id: str
    user_id: str
    revision: int
    scheduled_date: date | None
    status: str
    original_date: date | None = None
    completed_at: datetime | None = None
    title: str = "Rutina"
    exercises: tuple[Exercise, ...] = ()

    @classmethod
    def parse(cls, value: dict, user: str, previous: Session | None = None):
        if not isinstance(value, dict):
            raise Failure(400, "Sesión inválida")
        if "userId" in value and value["userId"] != user:
            raise Failure(409, "Sesión pertenece a otro usuario")
        qid = uid(value.get("questId"))
        revision = integer(value.get("revision"), 0)
        status = value.get("status", previous.status if previous else None)
        if status not in STATUSES:
            raise Failure(400, "Estado de sesión inválido")
        scheduled = value.get("scheduledDate", previous.scheduled_date.isoformat() if previous and previous.scheduled_date else None)
        scheduled = day(scheduled) if scheduled is not None else None
        if "originalScheduledDate" in value:
            original = day(value["originalScheduledDate"]) if value["originalScheduledDate"] is not None else None
        else:
            original = previous.original_date if previous else scheduled
        completed = value.get("completedAt", previous.completed_at.isoformat() if previous and previous.completed_at else None)
        title = value.get("title", previous.title if previous else "Rutina")
        if not isinstance(title, str) or not title.strip() or len(title) > 500:
            raise Failure(400, "Título inválido")
        rate = value.get("completionRate", 1)
        if type(rate) not in (int, float) or not math.isfinite(rate) or not 0 <= rate <= 1:
            raise Failure(400, "Cumplimiento de sesión inválido")
        exercises = previous.exercises if previous else ()
        if "exercises" in value:
            if not isinstance(value["exercises"], list) or len(value["exercises"]) > 50:
                raise Failure(400, "Ejercicios inválidos")
            exercises = tuple(Exercise.parse(x, rate < 1) for x in value["exercises"])
        completed = instant(completed) if completed else None
        if status == "COMPLETED" and revision > 0 and (completed is None or not exercises or rate < .8):
            raise Failure(400, "Cierre incompleto")
        if status != "COMPLETED" and completed is not None:
            raise Failure(400, "Instante de cierre incompatible")
        if scheduled and completed and scheduled > completed.astimezone(ZONE).date():
            raise Failure(400, "Cierre anterior a la fecha programada")
        return cls(qid, uid(user), revision, scheduled, status, original,
                   completed, title.strip(), exercises)

    def wire(self):
        return {"questId": self.quest_id, "userId": self.user_id, "revision": self.revision,
                "scheduledDate": self.scheduled_date.isoformat() if self.scheduled_date else None,
                "originalScheduledDate": self.original_date.isoformat() if self.original_date else None,
                "status": self.status, "completedAt": self.completed_at.isoformat() if self.completed_at else None,
                "title": self.title, "exercises": [e.wire() for e in self.exercises]}

    def on_time(self):
        return (self.status == "COMPLETED" and self.completed_at is not None and
                (self.scheduled_date is None or self.completed_at.astimezone(ZONE).date() <= self.scheduled_date))

@dataclass(frozen=True)
class Event:
    event_id: str
    event_type: str
    occurred_at: datetime
    user_id: str
    data: dict
    digest: str

@dataclass(frozen=True)
class Compliance:
    currentDays: int = 0
    bestDays: int = 0
    currentWeeks: int = 0
    bestWeeks: int = 0
    completedDaysThisWeek: int = 0
    plannedDaysThisWeek: int = 0
    pausedSessionsThisWeek: int = 0
    rescheduledSessionsThisWeek: int = 0

    def wire(self):
        return asdict(self)

@dataclass(frozen=True)
class DaySnapshot:
    user_id: str
    date: date
    finalized: bool
    sessions: tuple[Session, ...]
