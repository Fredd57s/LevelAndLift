"""T18: profile and consent checks with the isolated service stack."""

import json

from isolated_stack import api, isolated_stack


def main():
    with isolated_stack() as stack:
        origin = stack.origin
        captured = stack.model.requests
        alice, bob = stack.register(), stack.register()
        token, other = alice["token"], bob["token"]
        profile = "/api/athlete/profile"
        notes = "Evitar saltos y descansar más.\nPrefiero movimientos de bajo impacto."
        draft = {
            "version": 0, "goal": "STRENGTH", "experience": "BEGINNER",
            "equipment": ["DUMBBELLS"], "trainingAdaptations": ["LOW_IMPACT"],
            "trainingAdaptationNotes": notes,
            "sharedFields": ["goal", "trainingAdaptations"],
        }
        api(origin, "PUT", profile, 400, {**draft, "trainingAdaptationNotes": "x" * 1001}, token)
        api(origin, "PUT", profile, 400, {
            **draft, "trainingAdaptationNotes": "  ",
            "sharedFields": ["trainingAdaptationNotes"],
        }, token)
        api(origin, "PUT", profile, body=draft, token=token)
        saved = api(origin, "GET", profile, token=token)
        assert saved["trainingAdaptations"] == ["LOW_IMPACT"]
        assert saved["trainingAdaptationNotes"] == notes
        unrelated = api(origin, "GET", profile, token=other)
        assert unrelated["goal"] is None
        assert unrelated["trainingAdaptations"] == []
        assert unrelated["trainingAdaptationNotes"] is None
        api(origin, "PUT", profile, 409, draft, token)
        chat = {"messages": [{"role": "user", "content": "Dame una orientación"}]}
        answer = api(origin, "POST", "/api/ai/chat", body=chat, token=token)
        assert "STRENGTH" in answer["answer"]
        prompt = json.dumps(captured[-1])
        assert "LOW_IMPACT" in prompt
        assert "trainingAdaptationNotes" not in prompt
        assert "BEGINNER" not in prompt and "DUMBBELLS" not in prompt
        assert alice["id"] not in prompt
        draft.update(version=1, sharedFields=["goal", "trainingAdaptations", "trainingAdaptationNotes"])
        api(origin, "PUT", profile, body=draft, token=token)
        answer = api(origin, "POST", "/api/ai/chat", body=chat, token=token)
        messages = captured[-1]["messages"]
        assert json.loads(messages[-1]["content"])["trainingAdaptationNotes"] == notes
        assert all("Evitar saltos" not in message["content"] for message in messages if message["role"] == "system")
        history = api(origin, "GET", f"/api/ai/conversations/{answer['conversationId']}", token=token)
        assert history["messages"][0]["content"] == chat["messages"][0]["content"]
        api(origin, "POST", "/api/ai/chat", body=chat, token=other)
        prompt = json.dumps(captured[-1])
        assert "STRENGTH" not in prompt and "LOW_IMPACT" not in prompt
        assert "trainingAdaptationNotes" not in prompt

        quest = api(origin, "POST", "/api/quests", 201, {
            "title": "Rutina de prueba",
            "exercises": [{"name": "Press", "sets": 2, "reps": 8, "weightKg": 0}],
        }, token)
        recommendation = {"questId": quest["questId"]}
        route = "/api/progression/recommendation"
        suggestion = api(origin, "POST", route, body=recommendation, token=token)
        prompt = json.dumps(captured[-1])
        assert "STRENGTH" in prompt and "LOW_IMPACT" in prompt
        assert "Evitar saltos" in prompt

        routine_route = "/api/ai/routine-draft"
        routine = {"weekdays": [2, 4], "equipment": ["BODYWEIGHT"]}
        api(origin, "POST", routine_route, body=routine, token=token)
        criteria = json.loads(captured[-1]["messages"][-1]["content"])
        assert criteria["trainingAdaptations"] == ["LOW_IMPACT"]
        assert criteria["trainingAdaptationNotes"] == notes

        draft.update(version=2, sharedFields=[])
        api(origin, "PUT", profile, body=draft, token=token)
        saved = api(origin, "GET", profile, token=token)
        assert saved["trainingAdaptations"] == ["LOW_IMPACT"]
        assert saved["trainingAdaptationNotes"] == notes
        stack.restart_ai()
        follow = {
            "conversationId": answer["conversationId"],
            "messages": [{"role": "user", "content": "Otra pregunta"}],
        }
        api(origin, "POST", "/api/ai/chat", body=follow, token=token)
        prompt = json.dumps(captured[-1], ensure_ascii=False)
        assert "STRENGTH" not in prompt and "LOW_IMPACT" not in prompt
        assert "Dame una orientación" not in prompt and "trainingAdaptationNotes" not in prompt
        updated = api(origin, "POST", route, body=recommendation, token=token)
        assert updated["id"] != suggestion["id"]
        prompt = json.dumps(captured[-1])
        assert "STRENGTH" not in prompt and "LOW_IMPACT" not in prompt
        assert "trainingAdaptationNotes" not in prompt
        api(origin, "POST", routine_route, body=routine, token=token)
        prompt = json.dumps(captured[-1])
        assert "LOW_IMPACT" not in prompt and "trainingAdaptationNotes" not in prompt
        draft.update(version=3, trainingAdaptationNotes=None)
        cleared = api(origin, "PUT", profile, body=draft, token=token)
        assert cleared["trainingAdaptationNotes"] is None
        api(origin, "POST", "/api/auth/logout", 204, token=token)
        api(origin, "GET", profile, 401, token=token)
        print("PASS: two accounts, profile consent, recommendations, AI restart, revocation and logout")


if __name__ == "__main__":
    main()
