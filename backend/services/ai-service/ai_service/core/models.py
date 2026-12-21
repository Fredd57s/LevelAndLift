from dataclasses import dataclass
from datetime import datetime
from typing import Literal
from uuid import UUID


class ServiceError(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status


@dataclass(frozen=True)
class Message:
    role: Literal["user", "assistant", "system"]
    content: str


@dataclass(frozen=True)
class Conversation:
    id: UUID
    owner_id: UUID
    title: str
    messages: list[Message]
    created_at: datetime
    updated_at: datetime
    version: int = 1
    profile_revision: int = 0


@dataclass(frozen=True)
class Suggestion:
    id: UUID
    owner_id: UUID
    quest_id: str | None
    fingerprint: str
    title: str
    recommendation: str
    created_at: datetime


@dataclass(frozen=True)
class ProfileContext:
    revision: int
    values: dict
