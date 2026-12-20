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
        draft = {
            "version": 0, "goal": "STRENGTH", "experience": "BEGINNER",
            "equipment": ["DUMBBELLS"], "sharedFields": ["goal"],
        }
        api(origin, "PUT", profile, body=draft, token=token)
        assert api(origin, "GET", profile, token=other)["goal"] is None
        api(origin, "PUT", profile, 409, draft, token)
        chat = {"messages": [{"role": "user", "content": "Dame una orientación"}]}
        answer = api(origin, "POST", "/api/ai/chat", body=chat, token=token)
        assert "STRENGTH" in answer["answer"]
        prompt = json.dumps(captured[-1])
        assert "BEGINNER" not in prompt and "DUMBBELLS" not in prompt
        assert alice["id"] not in prompt
        api(origin, "POST", "/api/ai/chat", body=chat, token=other)
        assert "STRENGTH" not in json.dumps(captured[-1])

        quest = api(origin, "POST", "/api/quests", 201, {
            "title": "Rutina de prueba",
            "exercises": [{"name": "Press", "sets": 2, "reps": 8, "weightKg": 0}],
        }, token)
        recommendation = {"questId": quest["questId"]}
        route = "/api/progression/recommendation"
        suggestion = api(origin, "POST", route, body=recommendation, token=token)
        assert "STRENGTH" in json.dumps(captured[-1])

        draft.update(version=1, sharedFields=[])
        api(origin, "PUT", profile, body=draft, token=token)
        stack.restart_ai()
        follow = {
            "conversationId": answer["conversationId"],
            "messages": [{"role": "user", "content": "Otra pregunta"}],
        }
        api(origin, "POST", "/api/ai/chat", body=follow, token=token)
        prompt = json.dumps(captured[-1], ensure_ascii=False)
        assert "STRENGTH" not in prompt and "Dame una orientación" not in prompt
        updated = api(origin, "POST", route, body=recommendation, token=token)
        assert updated["id"] != suggestion["id"]
        assert "STRENGTH" not in json.dumps(captured[-1])
        api(origin, "POST", "/api/auth/logout", 204, token=token)
        api(origin, "GET", profile, 401, token=token)
        print("PASS: two accounts, profile consent, recommendations, AI restart, revocation and logout")


if __name__ == "__main__":
    main()
