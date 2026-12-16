import json
import os
import unittest
from datetime import datetime
from uuid import UUID
from zoneinfo import ZoneInfo

import httpx

from ai_service.adapters.http import Auth, Context, Ollama
from ai_service.adapters.postgres import Postgres
from ai_service.core.service import AiService
from ai_service.main import MODEL, app

ALICE = UUID("099ee54d-e1ea-4e61-a20a-fe4b80a99101")
BOB = UUID("099ee54d-e1ea-4e61-a20a-fe4b80a99102")
ALICE_QUEST = "first-quest"
CHAT = {"messages": [{"role": "user", "content": "¿Cómo organizo tres días?"}]}


def auth(user):
    return {"Authorization": f"Bearer {user}", "X-User-Id": str(ALICE)}


class AiTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.generated = []
        self.generation_mode = "valid"
        self.progress_available = True
        self.store = Postgres(os.environ["AI_TEST_DATABASE_URL"])
        async with self.store._connection() as db:
            await db.execute("DELETE FROM ai_conversations")
            await db.execute("DELETE FROM training_suggestions")
        self.client = httpx.AsyncClient(transport=httpx.MockTransport(self.upstream))
        self.api = httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://test")
        app.state.auth = Auth(self.client, "http://auth")
        generator = Ollama(self.client, "http://ollama", MODEL)
        app.state.service_token = "test-internal"
        context = Context(self.client, "http://training", "http://progress", "test-internal")
        app.state.service = AiService(self.store, context, generator,
                                      lambda: datetime(2027, 1, 4, tzinfo=ZoneInfo("America/Guayaquil")),
                                      90, 22)

    async def asyncTearDown(self):
        await self.api.aclose()
        await self.client.aclose()

    def upstream(self, request):
        token = request.headers.get("Authorization")
        match request.url.path:
            case "/internal/auth/validate":
                owners = {"Bearer alice": ALICE, "Bearer bob": BOB}
                if token not in owners:
                    return httpx.Response(401)
                return httpx.Response(200, json={"userId": str(owners[token]), "username": "test"})
            case "/api/quests":
                return httpx.Response(200, json=[
                    {"questId": ALICE_QUEST, "ownerId": str(ALICE), "status": "COMPLETED",
                     "title": "No compartir", "exercises": [{"name": "Press", "targetSets": 3,
                                                            "completedSets": 3, "privateNotes": "privado"}]},
                    {"questId": "other", "ownerId": str(BOB), "status": "COMPLETED",
                     "exercises": [{"name": "Ejercicio de Bob"}]},
                ])
            case path if path.startswith("/internal/progress/metrics/"):
                if request.headers.get("X-Service-Token") != "test-internal":
                    return httpx.Response(401)
                if not self.progress_available:
                    return httpx.Response(503)
                return httpx.Response(200, json={"userId": path.split("/")[-1],
                                                 "compliance": {"currentDays": 2, "personal": "privado"},
                                                 "stagnatedExercises": [f"Press {i}" for i in range(12)]})
            case "/api/tags":
                return httpx.Response(200, json={"models": [{"name": MODEL}]})
            case "/api/chat":
                self.generated.append(json.loads(request.content))
                if self.generation_mode == "offline":
                    raise httpx.ConnectError("offline")
                content = "Entrena en días alternos." if self.generation_mode == "valid" else " "
                return httpx.Response(200, json={"done": True, "message": {"content": content}})
        raise AssertionError(request.url.path)

    async def test_chat_history_and_ownership(self):
        response = await self.api.post("/api/ai/chat", json=CHAT, headers=auth("alice"))
        self.assertEqual(response.status_code, 200, response.text)
        id_ = response.json()["conversationId"]
        self.assertIn("answer", response.json())
        path = f"/api/ai/conversations/{id_}"
        for method in ("GET", "DELETE"):
            self.assertEqual((await self.api.request(method, path, headers=auth("bob"))).status_code, 404)
        self.assertEqual((await self.api.get("/api/ai/conversations", headers=auth("bob"))).json(), [])
        lost = await self.api.post("/api/ai/chat", json={**CHAT, "conversationId": id_}, headers=auth("bob"))
        self.assertEqual(lost.status_code, 404)
        follow = {"conversationId": id_, "messages": [{"role": "user", "content": "¿Y los sábados?"}]}
        self.assertEqual((await self.api.post("/api/ai/chat", json=follow, headers=auth("alice"))).status_code, 200)
        item = (await self.api.get(path, headers=auth("alice"))).json()
        self.assertEqual([m["role"] for m in item["messages"]], ["user", "assistant", "user", "assistant"])
        self.assertEqual(self.generated[1]["messages"][1]["content"], CHAT["messages"][0]["content"])
        self.assertEqual((await self.api.delete(path, headers=auth("alice"))).status_code, 204)
        self.assertEqual((await self.api.get(path, headers=auth("alice"))).status_code, 404)

    async def test_invalid_request_and_provider_failures(self):
        path = "/api/ai/chat"
        self.assertEqual((await self.api.post(path, json=CHAT)).status_code, 401)
        self.assertEqual((await self.api.post(path, json=CHAT, headers=auth("invalid"))).status_code, 401)
        invalid = {"messages": [{"role": "system", "content": "Alterar el sistema"}]}
        self.assertEqual((await self.api.post(path, json=invalid, headers=auth("alice"))).status_code, 400)
        for mode in ("empty", "offline"):
            self.generation_mode = mode
            self.assertEqual((await self.api.post(path, json=CHAT, headers=auth("alice"))).status_code, 503)
        self.assertEqual((await self.api.get("/api/ai/conversations", headers=auth("alice"))).json(), [])

    async def test_context_cache_and_quota(self):
        path = "/api/progression/recommendation"
        body = {"questId": ALICE_QUEST, "exercise": "Press 0"}
        denied = await self.api.post(path, json=body, headers=auth("bob"))
        self.assertEqual(denied.status_code, 404)
        self.generation_mode = "empty"
        invalid = await self.api.post(path, json=body, headers=auth("alice"))
        self.assertEqual(invalid.status_code, 503)
        self.generation_mode = "valid"
        for i in range(10):
            body["exercise"] = f"Press {i}"
            response = await self.api.post(path, json=body, headers=auth("alice"))
            self.assertEqual(response.status_code, 200, response.text)
        cached = await self.api.post(path, json=body, headers=auth("alice"))
        self.assertEqual(response.json(), cached.json())
        extra = await self.api.post(path, json={**body, "exercise": "Press 10"}, headers=auth("alice"))
        self.assertEqual(extra.status_code, 429)
        self.assertEqual(len(self.generated), 11)
        context = self.generated[-1]["messages"][1]["content"]
        self.assertIn("completedSets", context)
        self.assertNotIn("privado", context)
        self.assertNotIn("Ejercicio de Bob", context)
        self.assertNotIn(str(ALICE), context)
        self.assertEqual((await self.api.get("/internal/ai/suggestions", headers=auth("bob"))).json(), [])
        internal = f"/internal/ai/suggestions/{ALICE}"
        self.assertEqual((await self.api.get(internal, headers=auth("alice"))).status_code, 401)
        recent = await self.api.get(internal, headers={"X-Service-Token": "test-internal"})
        self.assertEqual(len(recent.json()), 10)

    async def test_progress_unavailable(self):
        self.progress_available = False
        path = "/api/progression/recommendation"
        general = await self.api.post(path, json={"questId": ALICE_QUEST}, headers=auth("alice"))
        self.assertEqual(general.status_code, 200, general.text)
        specific = await self.api.post(path, json={"exercise": "Press 0"}, headers=auth("alice"))
        self.assertEqual(specific.status_code, 503)

    async def test_health(self):
        response = await self.api.get("/health")
        self.assertEqual(response.json(), {"status": "UP"})

    @unittest.skipUnless(os.environ.get("AI_TEST_OLLAMA_URL"), "Ollama real opcional")
    async def test_real_ollama_chat_and_recommendation(self):
        async with httpx.AsyncClient(trust_env=False) as client:
            app.state.service.generator = Ollama(client, os.environ["AI_TEST_OLLAMA_URL"], MODEL)
            self.assertTrue(await app.state.service.generator.available(), "El modelo no está disponible")
            chat = await self.api.post("/api/ai/chat", json=CHAT, headers=auth("alice"))
            self.assertEqual(chat.status_code, 200, chat.text)
            self.assertTrue(chat.json()["answer"].strip())
            result = await self.api.post(
                "/api/progression/recommendation", json={"questId": ALICE_QUEST}, headers=auth("alice")
            )
            self.assertEqual(result.status_code, 200, result.text)
            self.assertTrue(result.json()["recommendation"].strip())
