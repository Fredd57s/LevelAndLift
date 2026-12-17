from contextlib import contextmanager
from copy import deepcopy
from datetime import datetime, date, time, timezone
from uuid import uuid4
from progress.core.model import Session, ZONE, canonical
from progress.adapters.codec import decode

USER = "550e8400-e29b-41d4-a716-446655440000"

def payload(day, status="PENDING", revision=1, quest=None, weight=20, reps=10, name="Squat"):
    value = {"questId": quest or str(uuid4()), "revision": revision, "scheduledDate": day.isoformat() if day else None,
             "status": status, "title": "Rutina"}
    if status == "COMPLETED":
        done = day or date(2026, 10, 1)
        value.update(completedAt=datetime.combine(done, time(12), tzinfo=ZONE).astimezone(timezone.utc).isoformat(),
                     exercises=[{"name": name, "sets": 3, "reps": reps, "weightKg": weight, "targetSets": 3}], completionRate=1)
    return value

def session(day, status="COMPLETED", **kwargs):
    return Session.parse(payload(day, status, **kwargs), USER)

def envelope(kind, user=USER, data=None, event_id=None, at="2026-11-03T17:00:00Z"):
    return {"eventId": event_id or str(uuid4()), "eventType": kind, "source": "training-service", "version": 1,
            "occurredAt": at, "data": {"userId": user, **(data or {})}}

def event(kind, user=USER, data=None, **kwargs):
    return decode(canonical(envelope(kind,user,data,**kwargs)).encode())

class Memory:
    def __init__(self):
        self.users, self.quests, self.inbox, self.pause_rows, self.reviewed, self.alerts, self.outbox = {}, {}, {}, {}, set(), set(), {}
    @contextmanager
    def uow(self, user):
        before = deepcopy(self.__dict__)
        self.users.setdefault(user, {"revision": 0, "summary": None, "best_days": 0, "best_weeks": 0, "cached_suggestions": []})
        try:
            yield MemoryRepo(self,user)
        except Exception:
            self.__dict__ = before
            raise

class MemoryRepo:
    def __init__(self, db, user): self.db, self.user = db, user
    def seen(self, id): return self.db.inbox.get(id)
    def mark_seen(self, e): self.db.inbox[e.event_id] = e.digest
    def session(self, id): return self.db.quests.get(id)
    def sessions(self): return [s for s in self.db.quests.values() if s.user_id == self.user]
    def put_session(self, s): self.db.quests[s.quest_id] = s
    def pause(self, id): return self.db.pause_rows.get(id)
    def put_pause(self, p): self.db.pause_rows[p["id"]] = p
    def pauses(self): return [p for p in self.db.pause_rows.values() if p["ownerId"] == self.user]
    def state(self): return self.db.users[self.user]
    def save_summary(self, s, today, revision): self.state().update(summary=s, revision=revision, best_days=s["bestDays"], best_weeks=s["bestWeeks"])
    def reviewed(self, day): return (self.user,day) in self.db.reviewed
    def mark_reviewed(self, day, result): self.db.reviewed.add((self.user,day))
    def mark_alert(self, exercise, week):
        key = (self.user,exercise,week)
        if key in self.db.alerts:return False
        self.db.alerts.add(key);return True
    def emit(self, id, kind, now, data): self.db.outbox.setdefault(id, {"eventType":kind,"data":data})
    def cached_suggestions(self): return self.state()["cached_suggestions"]
    def cache_suggestions(self, s): self.state()["cached_suggestions"]=s

class Training:
    def __init__(self): self.quests, self.days = {}, {}
    def session(self, user, quest):
        from progress.core.model import Failure
        if quest not in self.quests: raise Failure(503,"Missing test snapshot")
        return self.quests[quest]
    def day(self,user,day):
        from progress.core.model import Failure
        if (user,day) not in self.days: raise Failure(503,"Missing day snapshot")
        return self.days[user,day]
