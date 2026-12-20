from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from uuid import uuid4
from zoneinfo import ZoneInfo

import pytest

from isolated_stack import api


QUESTS = "/api/quests"
PLAN = "/api/planning/schedule"
CHAT = "/api/ai/chat"
DRAFT = "/api/ai/routine-draft"
CONVERSATIONS = "/api/ai/conversations"
RECOMMENDATION = "/api/progression/recommendation"
EXECUTION = {"sets": 2, "reps": 8, "weightKg": 10}


def today():
    return datetime.now(ZoneInfo("America/Guayaquil")).date()


def targets(count):
    return [{"name": f"Press {number + 1}", **EXECUTION} for number in range(count)]


def chat_body():
    return {"messages": [{"role": "user", "content": "Sugiere en una frase cómo repartir tres entrenamientos semanales."}]}


def test_recurrence_pause_and_repeated_schedule(stack):
    athlete, another = stack.register(), stack.register()
    owner, stranger = athlete["token"], another["token"]
    first_day = today()
    last_day = first_day + timedelta(weeks=1)
    body = {
        "requestKey": str(uuid4()), "title": "Serie semanal", "exercises": targets(1),
        "start": first_day.isoformat(), "end": last_day.isoformat(),
        "weekdays": [first_day.isoweekday()], "intervalWeeks": 1,
    }

    with ThreadPoolExecutor(max_workers=2) as workers:
        responses = list(workers.map(lambda _: api(stack.origin, "POST", PLAN, body=body, token=owner), range(2)))
    original, retry = ([quest["questId"] for quest in result] for result in responses)
    assert len(set(original)) == 2
    assert original == retry
    assert [quest["scheduledDate"] for quest in responses[0]] == [first_day.isoformat(), last_day.isoformat()]

    api(stack.origin, "POST", PLAN, 409, {**body, "title": "Serie distinta"}, owner)
    assert api(stack.origin, "GET", QUESTS, token=stranger) == []
    with stack.db("training_test") as db:
        assert db.execute("SELECT count(*) FROM training_plans WHERE owner_id = %s", (athlete["id"],)).fetchone() == (1,)

    api(stack.origin, "POST", "/api/planning/pause", body={"end": first_day.isoformat(), "reason": "AGENDA"},
        token=owner)
    paused = {quest["questId"]: quest["status"] for quest in api(stack.origin, "GET", QUESTS, token=owner)}
    assert paused == {original[0]: "PAUSED", original[1]: "PENDING"}

    api(stack.origin, "POST", "/api/planning/resume", token=owner)
    with stack.db("training_test") as db:
        rows = db.execute("SELECT id, status FROM routine_quests WHERE owner_id = %s", (athlete["id"],)).fetchall()
    assert dict(rows) == {quest_id: "PENDING" for quest_id in original}


def test_execution_and_completion_require_owner_and_eighty_percent(stack):
    athlete, another = stack.register(), stack.register()
    owner, stranger = athlete["token"], another["token"]
    first = today()
    quest, future = api(stack.origin, "POST", PLAN, body={
        "requestKey": str(uuid4()), "title": "Misión de prueba", "exercises": targets(5),
        "dates": [first.isoformat(), (first + timedelta(days=1)).isoformat()],
    }, token=owner)
    quest_id = quest["questId"]
    close = {"questId": quest_id}
    paths = [f"{QUESTS}/{quest_id}/exercises/{exercise['id']}" for exercise in quest["exercises"]]
    future_exercise = f"{QUESTS}/{future['questId']}/exercises/{future['exercises'][0]['id']}"

    api(stack.origin, "PUT", paths[0], 404, EXECUTION, stranger)
    api(stack.origin, "POST", QUESTS + "/complete", 404, close, stranger)
    api(stack.origin, "PUT", future_exercise, 409, EXECUTION, owner)
    for path in paths[:3]:
        api(stack.origin, "PUT", path, 204, EXECUTION, owner)
    api(stack.origin, "PUT", paths[0], 204, EXECUTION, owner)
    api(stack.origin, "POST", QUESTS + "/complete", 409, close, owner)

    api(stack.origin, "PUT", paths[3], 204, EXECUTION, owner)
    api(stack.origin, "POST", QUESTS + "/complete", body=close, token=owner)
    api(stack.origin, "POST", QUESTS + "/complete", 409, close, owner)

    assert stack.model.reservations.count((quest_id, athlete["id"])) == 1
    with stack.db("training_test") as db:
        assert db.execute("SELECT status FROM routine_quests WHERE id = %s", (quest_id,)).fetchone() == ("COMPLETED",)
        repetitions = db.execute("""
            SELECT completed_sets, completed_reps FROM quest_exercises WHERE quest_id = %s ORDER BY exercise_order
        """, (quest_id,)).fetchall()
        assert repetitions == [(2, 8)] * 4 + [(0, 0)]
        assert db.execute("""
            SELECT count(*) FROM training_outbox
            WHERE event_type = 'training.completed' AND payload::jsonb #>> '{data,questId}' = %s
        """, (quest_id,)).fetchone() == (1,)


def test_chat_history_is_private_and_survives_service_restart(stack):
    owner, stranger = stack.register()["token"], stack.register()["token"]
    api(stack.origin, "POST", CHAT, 401, chat_body())
    api(stack.origin, "GET", "/internal/auth/validate", 404, token=owner)
    answer = api(stack.origin, "POST", CHAT, body=chat_body(), token=owner)
    assert answer["answer"].strip()
    conversation_id = answer["conversationId"]
    detail = f"{CONVERSATIONS}/{conversation_id}"
    stack.restart_ai()
    assert [row["id"] for row in api(stack.origin, "GET", CONVERSATIONS, token=owner)] == [conversation_id]
    original = api(stack.origin, "GET", detail, token=owner)["messages"]
    assert [message["role"] for message in original] == ["user", "assistant"]
    assert api(stack.origin, "GET", CONVERSATIONS, token=stranger) == []
    api(stack.origin, "GET", detail, 404, token=stranger)
    api(stack.origin, "DELETE", detail, 404, token=stranger)
    api(stack.origin, "DELETE", detail, 204, token=owner)
    api(stack.origin, "GET", detail, 404, token=owner)
    api(stack.origin, "POST", "/api/auth/logout", 204, token=owner)
    api(stack.origin, "GET", CONVERSATIONS, 401, token=owner)


def test_recommendation_is_cached_and_persisted_for_owner(stack):
    athlete, another = stack.register(), stack.register()
    owner, stranger = athlete["token"], another["token"]
    quest = api(stack.origin, "POST", QUESTS, 201,
                {"title": "Entrenamiento privado", "exercises": targets(1)}, owner)
    body = {"questId": quest["questId"]}
    recommendation = api(stack.origin, "POST", RECOMMENDATION, body=body, token=owner)
    assert recommendation["recommendation"].strip()
    assert recommendation["questId"] == quest["questId"]
    api(stack.origin, "POST", RECOMMENDATION, 404, body, stranger)
    model_calls = len(stack.model.requests)
    stack.restart_ai()
    retry = api(stack.origin, "POST", RECOMMENDATION, body=body, token=owner)
    assert retry["id"] == recommendation["id"]
    assert len(stack.model.requests) == model_calls
    with stack.db("ai_test") as db:
        assert db.execute("""
            SELECT id::text, quest_id FROM training_suggestions WHERE owner_id = %s
        """, (athlete["id"],)).fetchall() == [(recommendation["id"], quest["questId"])]


def test_draft_only_creates_missions_after_explicit_confirmation(stack):
    athlete = stack.register()
    owner = athlete["token"]
    draft = api(stack.origin, "POST", DRAFT, body={"weekdays": [2, 4], "equipment": ["BODYWEIGHT"]}, token=owner)
    assert draft["weekdays"] == [2, 4]
    assert draft["title"] == "Rutina de prueba"
    exercise = draft["exercises"][0]
    assert exercise["catalogId"] and exercise["weightKg"] == 0
    assert api(stack.origin, "GET", QUESTS, token=owner) == []
    first = today()
    confirmation = {
        "requestKey": str(uuid4()), "title": "Borrador editado",
        "dates": [first.isoformat(), (first + timedelta(days=1)).isoformat()],
        "exercises": [{**exercise, "reps": 12}],
    }
    api(stack.origin, "POST", PLAN, 400, {**confirmation, "exercises": [{**exercise, "sets": -1}]}, owner)
    with stack.db("training_test") as db:
        assert db.execute("SELECT count(*) FROM routine_quests WHERE owner_id = %s", (athlete["id"],)).fetchone() == (0,)

    confirmed = api(stack.origin, "POST", PLAN, body=confirmation, token=owner)
    assert len(confirmed) == 2
    for quest in confirmed:
        assert quest["title"] == confirmation["title"]
        assert quest["exercises"][0]["targetReps"] == 12
    with stack.db("training_test") as db:
        rows = db.execute("""
            SELECT q.name, e.catalog_id::text, e.target_reps FROM routine_quests q
            JOIN quest_exercises e ON e.quest_id = q.id WHERE q.owner_id = %s
        """, (athlete["id"],)).fetchall()
    assert rows == [(confirmation["title"], exercise["catalogId"], 12)] * 2


@pytest.mark.parametrize(("model_mode", "draft_status"), [("invalid", 502), ("unavailable", 503)])
def test_model_failure_leaves_no_conversation_or_mission(stack, monkeypatch, model_mode, draft_status):
    owner = stack.register()["token"]
    monkeypatch.setattr(stack.model, "mode", model_mode)
    api(stack.origin, "POST", CHAT, 503, chat_body(), owner, timeout=30)
    api(stack.origin, "POST", DRAFT, draft_status, {}, owner, timeout=30)
    assert api(stack.origin, "GET", CONVERSATIONS, token=owner) == []
    assert api(stack.origin, "GET", QUESTS, token=owner) == []


def test_training_remains_available_without_ai_service(stack):
    owner = stack.register()["token"]
    stack.stop("ai")
    try:
        api(stack.origin, "POST", DRAFT, 503, {}, owner)
        assert api(stack.origin, "GET", "/health")["status"] == "UP"
        api(stack.origin, "POST", QUESTS, 201, {"title": "Entrenamiento", "exercises": targets(1)}, owner)
        assert len(api(stack.origin, "GET", QUESTS, token=owner)) == 1
    finally:
        stack.restart_ai()


def test_real_ollama_chat_and_draft(stack, request):
    if not request.config.getoption("--real-ollama"):
        pytest.skip("Ejecutar con --real-ollama para probar el modelo local")
    owner = stack.register()["token"]
    stack.restart_ai(real=True)
    try:
        short_question = {"messages": [{"role": "user", "content": "Da un consejo de ejercicio en diez palabras."}]}
        chat = api(stack.origin, "POST", CHAT, body=short_question, token=owner, timeout=110)
        assert chat["conversationId"] and chat["answer"].strip()
        draft = api(stack.origin, "POST", DRAFT, body={"weekdays": [2, 4]}, token=owner, timeout=110)
        assert draft["title"].strip() and draft["weekdays"] == [2, 4] and draft["exercises"]
        assert all(exercise["catalogId"] and exercise["weightKg"] == 0 for exercise in draft["exercises"])
        assert api(stack.origin, "GET", QUESTS, token=owner) == []
    finally:
        stack.restart_ai()
