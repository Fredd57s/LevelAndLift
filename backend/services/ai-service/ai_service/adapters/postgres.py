from contextlib import asynccontextmanager
from dataclasses import asdict

import psycopg
from psycopg.rows import dict_row
from psycopg.types.json import Jsonb

from ..core.models import Conversation, Message, ServiceError, Suggestion
from ..core.service import DAILY_LIMIT

FIELDS = "id, owner_id, quest_id, fingerprint, title, recommendation, created_at"


class Postgres:
    def __init__(self, url: str):
        self.url = url

    @asynccontextmanager
    async def _connection(self):
        if not self.url:
            raise ServiceError(503, "Base de IA sin configurar")
        try:
            async with await psycopg.AsyncConnection.connect(
                self.url, connect_timeout=3, row_factory=dict_row
            ) as connection:
                await connection.execute("SET LOCAL statement_timeout = '2500ms'")
                yield connection
        except psycopg.Error:
            raise ServiceError(503, "Base de IA temporalmente indisponible") from None

    async def ready(self):
        async with self._connection() as db:
            await db.execute("SELECT id, profile_revision FROM ai_conversations WHERE false")
            await db.execute("SELECT id FROM training_suggestions WHERE false")

    async def conversations(self, owner, limit, offset):
        async with self._connection() as db:
            rows = await db.execute("""
                SELECT id, title, created_at, updated_at FROM ai_conversations
                WHERE owner_id=%s ORDER BY updated_at DESC, id LIMIT %s OFFSET %s
                """, (owner, limit, offset))
            return await rows.fetchall()

    async def conversation(self, owner, id_):
        async with self._connection() as db:
            cursor = await db.execute("""
                SELECT * FROM ai_conversations WHERE owner_id=%s AND id=%s
                """, (owner, id_))
            row = await cursor.fetchone()
            if row is not None:
                row["messages"] = [Message(**message) for message in row["messages"]]
                return Conversation(**row)
            return None

    async def save_conversation(self, conversation):
        messages = Jsonb([asdict(message) for message in conversation.messages])
        async with self._connection() as db:
            if conversation.version == 1:
                await db.execute("""
                    INSERT INTO ai_conversations(id, owner_id, title, messages, created_at, updated_at, profile_revision)
                    VALUES (%s,%s,%s,%s,%s,%s,%s)
                    """, (conversation.id, conversation.owner_id, conversation.title,
                          messages, conversation.created_at, conversation.updated_at, conversation.profile_revision))
                return
            result = await db.execute("""
                UPDATE ai_conversations SET messages=%s, updated_at=%s, version=%s, profile_revision=%s
                WHERE id=%s AND owner_id=%s AND version=%s
                """, (messages, conversation.updated_at, conversation.version, conversation.profile_revision,
                      conversation.id, conversation.owner_id, conversation.version - 1))
            if result.rowcount == 0:
                raise ServiceError(409, "La conversación cambió. Actualiza el historial")

    async def delete_conversation(self, owner, id_):
        async with self._connection() as db:
            result = await db.execute("DELETE FROM ai_conversations WHERE owner_id=%s AND id=%s", (owner, id_))
            return result.rowcount == 1

    async def _suggestion(self, db, owner, day, fingerprint):
        result = await db.execute(
            f"SELECT {FIELDS} FROM training_suggestions WHERE owner_id=%s AND local_day=%s AND fingerprint=%s",
            (owner, day, fingerprint)
        )
        row = await result.fetchone()
        return Suggestion(**row) if row else None

    async def suggestion(self, owner, day, fingerprint):
        async with self._connection() as db:
            return await self._suggestion(db, owner, day, fingerprint)

    async def recent_suggestions(self, owner):
        async with self._connection() as db:
            rows = await db.execute(
                f"SELECT {FIELDS} FROM training_suggestions WHERE owner_id=%s ORDER BY local_day DESC, created_at DESC, id LIMIT 10",
                (owner,)
            )
            return [Suggestion(**row) for row in await rows.fetchall()]

    async def _count(self, db, owner, day):
        rows = await db.execute(
            "SELECT count(*) AS count FROM training_suggestions WHERE owner_id=%s AND local_day=%s",
            (owner, day)
        )
        return (await rows.fetchone())["count"]

    async def daily_count(self, owner, day):
        async with self._connection() as db:
            return await self._count(db, owner, day)

    async def save_suggestion(self, day, item):
        async with self._connection() as db:
            # Recheck under the same lock in case several instances generated suggestions.
            await db.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s, 0))",
                             (f"{item.owner_id}/{day}",))
            cached = await self._suggestion(db, item.owner_id, day, item.fingerprint)
            if cached:
                return cached
            if await self._count(db, item.owner_id, day) >= DAILY_LIMIT:
                raise ServiceError(429, "Llegaste al límite de 10 sugerencias diarias")
            await db.execute(
                f"INSERT INTO training_suggestions({FIELDS},local_day) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)",
                (item.id, item.owner_id, item.quest_id, item.fingerprint,
                 item.title, item.recommendation, item.created_at, day)
            )
            return item
