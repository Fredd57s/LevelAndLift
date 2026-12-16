from datetime import date
import re
import httpx
from progress.core.model import Failure, Session, DaySnapshot, uid, day

class Remote:
    def __init__(self, settings):
        self.settings = settings
        self.client = httpx.Client(timeout=httpx.Timeout(3, connect=2), follow_redirects=False)

    def close(self):
        self.client.close()

    def _get(self, url, headers):
        try:
            result = self.client.get(url, headers=headers)
            if result.status_code == 401 and "Authorization" in headers:
                raise Failure(401, "Sesión requerida o expirada")
            if result.status_code != 200:
                raise Failure(503, "Dependencia temporalmente no disponible")
            return result.json()
        except Failure:
            raise
        except (httpx.HTTPError, ValueError):
            raise Failure(503, "Dependencia temporalmente no disponible") from None

    def _headers(self):
        if not self.settings.secret:
            raise Failure(503, "Configura el contrato interno de servicios")
        return {"X-Service-Token": self.settings.secret}

    def validate(self, authorization):
        if not re.fullmatch(r"Bearer [A-Za-z0-9_-]{43}", authorization or ""):
            raise Failure(401, "Sesión requerida o expirada")
        value = self._get(self.settings.auth_url + "/internal/auth/validate", {"Authorization": authorization})
        try:
            if not isinstance(value.get("username"), str) or not value["username"].strip():
                raise ValueError()
            return uid(value.get("userId"))
        except (AttributeError, ValueError, Failure):
            raise Failure(503, "Respuesta de Autenticación inválida") from None

    def session(self, user, quest):
        value = self._get(self.settings.training_url + f"/internal/training/quests/{uid(quest)}/projection", self._headers())
        try:
            if value["userId"] != user or value["questId"] != quest:
                raise ValueError()
            return Session.parse(value, user)
        except (KeyError, TypeError, ValueError, Failure):
            raise Failure(503, "Instantánea de sesión inválida") from None

    def day(self, user, date):
        value = self._get(self.settings.training_url + f"/internal/training/users/{uid(user)}/days/{date.isoformat()}", self._headers())
        try:
            if value["userId"] != user or day(value["date"]) != date or type(value["finalized"]) is not bool:
                raise ValueError()
            sessions = tuple(Session.parse(x, user) for x in value["sessions"])
            if len({s.quest_id for s in sessions}) != len(sessions):
                raise ValueError()
            return DaySnapshot(user, date, value["finalized"], sessions)
        except (KeyError, TypeError, ValueError, Failure):
            raise Failure(503, "Instantánea diaria inválida") from None

    def recent(self, user):
        if not self.settings.ai_url:
            raise Failure(503, "IA no configurada")
        value = self._get(self.settings.ai_url + f"/internal/ai/suggestions/{uid(user)}", self._headers())
        if not isinstance(value, list) or len(value) > 100 or any(not isinstance(x, dict) or x.get("ownerId") != user for x in value):
            raise Failure(503, "Respuesta de sugerencias inválida")
        return value
