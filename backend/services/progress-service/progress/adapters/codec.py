import json
from progress.core.model import Event, Failure, instant, uid, fingerprint, integer

KINDS = {"training.scheduled", "training.rescheduled", "training.cancelled", "training.completed",
         "training.paused", "training.resumed"}

def decode(body: bytes) -> Event:
    try:
        if len(body) > 1048576:
            raise ValueError()
        root = json.loads(body, parse_constant=lambda _: (_ for _ in ()).throw(ValueError()))
        if root["eventType"] not in KINDS or root["source"] != "training-service" or integer(root["version"], 1, 1) != 1:
            raise ValueError()
        data = root["data"]
        if not isinstance(data, dict):
            raise ValueError()
        if root["eventType"] in {"training.paused", "training.resumed"}:
            if not isinstance(data.get("sessions"), list) or len(data["sessions"]) > 10000:
                raise ValueError()
        return Event(uid(root["eventId"]), root["eventType"], instant(root["occurredAt"]),
                     uid(data["userId"]), data, fingerprint(root))
    except (KeyError, TypeError, ValueError, Failure, UnicodeError):
        raise Failure(400, "Evento incompatible con el contrato v1") from None
