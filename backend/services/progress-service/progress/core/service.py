from datetime import timedelta
from .model import Event, Session, Failure, ZONE, uid, day, instant, integer, fingerprint, stable, monday
from .rules import compliance, stagnation
from progress.ports.outbound import UnitOfWork, Training, Clock

class ProgressService:
    def __init__(self, uow: UnitOfWork, training: Training, clock: Clock):
        self.uow, self.training, self.clock = uow, training, clock

    def _apply(self, repo, user, payload):
        if not isinstance(payload, dict):
            raise Failure(400, "Sesión inválida")
        qid = uid(payload.get("questId"))
        revision = integer(payload.get("revision"), 1)
        previous = repo.session(qid)
        if previous and previous.user_id != user:
            raise Failure(409, "La misión pertenece a otro usuario")
        if previous and revision < previous.revision:
            return
        next_revision = previous.revision + 1 if previous else 1
        if revision > next_revision:
            snapshot = self.training.session(user, qid)
            if snapshot.user_id != user or snapshot.quest_id != qid or snapshot.revision < revision:
                raise Failure(503, "Instantánea de entrenamiento incompleta")
            updated = snapshot
        else:
            updated = Session.parse(payload, user, previous)
        if updated.scheduled_date is None:
            raise Failure(400, "Los eventos nuevos requieren fecha programada")
        if previous and revision == previous.revision:
            if updated.wire() != previous.wire():
                raise Failure(409, "Misma revisión con contenido diferente")
            return
        if previous and previous.status == "COMPLETED" and updated.status != "COMPLETED":
            raise Failure(409, "No se puede reabrir una sesión completada")
        repo.put_session(updated)

    def consume(self, event: Event):
        with self.uow(uid(event.user_id)) as repo:
            seen = repo.seen(event.event_id)
            if seen:
                if seen != event.digest:
                    raise Failure(409, "eventId reutilizado con otro contenido")
                return
            data, kind = dict(event.data), event.event_type
            if kind in {"training.paused", "training.resumed"}:
                pid = uid(data.get("pauseId"))
                prior = repo.pause(pid)
                if prior and prior["ownerId"] != event.user_id:
                    raise Failure(409, "Pausa pertenece a otro usuario")
                if not prior or instant(prior["updatedAt"]) < event.occurred_at:
                    if kind == "training.paused":
                        start = day(data.get("start"))
                        end = day(data["end"]) if data.get("end") else None
                        reason = data.get("reason")
                        if (end and end < start) or reason not in {"PERSONAL", "HEALTH", "AGENDA"}:
                            raise Failure(400, "Pausa inválida")
                        pause = {"id": pid, "ownerId": event.user_id, "start": start.isoformat(),
                                 "end": end.isoformat() if end else None, "reason": reason,
                                 "resumedOn": prior.get("resumedOn") if prior else None}
                    else:
                        resumed = day(data.get("resumedOn"))
                        # A missing pause metadata snapshot is reconciled instead of inventing its start/reason.
                        if prior is None:
                            raise Failure(503, "Pausa inicial pendiente; reprocesar tras el evento de pausa")
                        pause = {**prior, "resumedOn": resumed.isoformat()}
                    pause["updatedAt"] = event.occurred_at.isoformat()
                    repo.put_pause(pause)
                for payload in data["sessions"]:
                    self._apply(repo, event.user_id, payload)
            else:
                if kind == "training.cancelled":
                    data["status"] = "CANCELLED"
                if kind == "training.completed":
                    data["status"] = "COMPLETED"
                self._apply(repo, event.user_id, data)
            self._refresh(repo, event.user_id)
            repo.mark_seen(event)

    def _refresh(self, repo, user):
        today = self.clock().astimezone(ZONE).date()
        history, state = repo.sessions(), repo.state()
        summary = compliance(history, today, state["best_days"], state["best_weeks"]).wire()
        revision = state["revision"]
        if state["summary"] != summary:
            revision += 1
            repo.emit(stable(f"progress.compliance:{user}:{revision}"), "progress.compliance", self.clock(),
                      {"userId": user, "revision": revision, "compliance": summary})
        repo.save_summary(summary, today, revision)
        alerts = stagnation(history, today)
        return {"userId": user, "revision": revision, "today": today.isoformat(),
                "timeZone": ZONE.key, "compliance": summary,
                "stagnatedExercises": [a["exercise"] for a in alerts], "exerciseMetrics": alerts,
                "pauses": repo.pauses(),
                "recentSessions": [s.wire() for s in sorted(history, key=lambda s: s.completed_at or instant("1970-01-01T00:00:00Z"), reverse=True) if s.status == "COMPLETED"][:5]}

    def metrics(self, user):
        with self.uow(uid(user)) as repo:
            return self._refresh(repo, user)

    def review(self, user):
        now = self.clock().astimezone(ZONE)
        # Ten-minute grace after local midnight. Past days are recovered after restarts, not only at cron time.
        before = now.date() if (now.hour, now.minute) >= (0, 10) else now.date() - timedelta(days=1)
        with self.uow(uid(user)) as repo:
            candidates = sorted({s.scheduled_date for s in repo.sessions()
                                 if s.scheduled_date is not None and s.scheduled_date < before})
            reference_days = {monday(now.date()) - timedelta(days=i) for i in range(1, 22)}
            if stagnation(repo.sessions(), now.date()):
                candidates = sorted(set(candidates) | {d for d in reference_days if d < before})
            for date in candidates:
                if repo.reviewed(date):
                    continue
                snapshot = self.training.day(user, date)
                if snapshot.user_id != user or snapshot.date != date or not snapshot.finalized:
                    raise Failure(503, "Día de entrenamiento pendiente de confirmación")
                local = [s for s in repo.sessions() if s.scheduled_date == date]
                ids = {s.quest_id for s in snapshot.sessions}
                for old in local:
                    if old.quest_id not in ids:
                        canonical = self.training.session(user, old.quest_id)
                        if canonical.user_id != user or canonical.quest_id != old.quest_id or canonical.revision < old.revision or (canonical.revision == old.revision and canonical != old) or canonical.scheduled_date == date:
                            raise Failure(503, "Día y sesión no coinciden en Entrenamientos")
                        repo.put_session(canonical)
                for item in snapshot.sessions:
                    if item.user_id != user or item.scheduled_date != date:
                        raise Failure(503, "Día de otro propietario o fecha")
                    previous = repo.session(item.quest_id)
                    if previous and (previous.user_id != user or previous.revision > item.revision):
                        raise Failure(503, "Instantánea diaria desactualizada")
                    if previous and ((previous.revision == item.revision and previous != item) or
                                     (previous.status == "COMPLETED" and item.status != "COMPLETED")):
                        raise Failure(503, "Instantánea diaria contradice una revisión confirmada")
                    repo.put_session(item)
                active = [s for s in snapshot.sessions if s.status not in {"PAUSED", "CANCELLED"}]
                missed = bool(active) and not all(s.on_time() for s in active)
                repo.mark_reviewed(date, "MISSED" if missed else "NEUTRAL")
                if missed:
                    repo.emit(stable(f"progress.missed:{user}:{date}"), "progress.missed", self.clock(),
                              {"userId": user, "scheduledDate": date.isoformat()})
            result = self._refresh(repo, user)
            # Alert only after authoritative final snapshots cover all 21 reference days.
            if all(repo.reviewed(d) for d in reference_days):
                for alert in result["exerciseMetrics"]:
                    week = day(alert["weekStart"])
                    if repo.mark_alert(alert["exercise"], week):
                        repo.emit(stable(f"progress.stagnated:{user}:{alert['exercise']}:{week}"),
                                  "progress.stagnated", self.clock(), {"userId": user, **alert})
