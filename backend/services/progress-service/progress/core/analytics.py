"""Read-only period analytics. No HTTP, database, event emission or framework imports."""
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, timedelta
import calendar
from .model import Failure, Session, ZONE, NEUTRAL, day, uid, monday
from progress.ports.outbound import AnalyticsHistory, Clock


@dataclass(frozen=True)
class AnalyticsQuery:
    start: date
    end: date
    group_by: str = "week"
    exercise: str | None = None
    catalog_id: str | None = None
    limit: int = 50
    offset: int = 0

    @classmethod
    def parse(cls, start, end, group_by="week", exercise=None, catalog_id=None, limit=50, offset=0):
        start, end = day(start), day(end)
        if end < start or (end - start).days >= 366 or end.year >= 9999:
            raise Failure(400, "Selecciona un rango de 1 a 366 días")
        if group_by not in {"week", "month"}:
            raise Failure(400, "Agrupa por week o month")
        if exercise is not None:
            if not isinstance(exercise, str) or not exercise.strip() or len(exercise.strip()) > 200:
                raise Failure(400, "Ejercicio inválido")
            exercise = exercise.strip().lower()
        if exercise is not None and catalog_id is not None:
            raise Failure(400, "Selecciona un nombre histórico o un identificador de catálogo")
        if catalog_id is not None:
            catalog_id = uid(catalog_id)
        if type(limit) is not int or not 1 <= limit <= 100 or type(offset) is not int or not 0 <= offset <= 1000000:
            raise Failure(400, "Paginación inválida")
        if start <= date.min + timedelta(days=(end - start).days + 1):
            raise Failure(400, "Rango de fechas inválido")
        return cls(start, end, group_by, exercise, catalog_id, limit, offset)

    def matches(self, exercise):
        if self.catalog_id is not None:
            return exercise.catalog_id is not None and exercise.catalog_id.lower() == self.catalog_id.lower()
        if self.exercise is not None:
            # Legacy names are a distinct identity: never merge unrelated catalogue IDs by label.
            return exercise.catalog_id is None and exercise.name == self.exercise
        return True

    @property
    def filtered(self):
        return self.exercise is not None or self.catalog_id is not None


def _period_start(value, group):
    return monday(value) if group == "week" else value.replace(day=1)


def _period_end(value, group):
    return value + timedelta(days=6) if group == "week" else value.replace(day=calendar.monthrange(value.year, value.month)[1])


def _round(value):
    return round(value, 6) if value is not None else None


def _compliance(sessions, start, end, today, query):
    days = defaultdict(list)
    neutral = 0
    unknown = 0
    for session in sessions:
        if session.scheduled_date is None or not start <= session.scheduled_date <= end:
            continue
        if query.filtered:
            if not session.exercises:
                if session.status not in NEUTRAL:
                    unknown += 1
                continue
            if not any(query.matches(e) for e in session.exercises):
                continue
        if session.status in NEUTRAL:
            neutral += 1
        else:
            days[session.scheduled_date].append(session)
    complete = missed = pending = 0
    for scheduled, items in days.items():
        if scheduled <= today and all(item.on_time() and (not query.filtered or all(e.eligible for e in item.exercises if query.matches(e))) for item in items):
            complete += 1
        elif scheduled < today:
            missed += 1
        else:
            pending += 1
    due = complete + missed
    return {"scope": "EXERCISE" if query.filtered else "ALL_SESSIONS", "plannedDays": len(days),
            "completedDays": complete, "missedDays": missed, "pendingDays": pending,
            "dueDays": due, "neutralSessions": neutral, "coverageComplete": unknown == 0,
            "unclassifiedSessions": unknown,
            "percentage": round(complete * 100 / due, 2) if due and not unknown else None}


def _summary(records, sessions, start, end, today, query):
    selected = [r for r in records if start <= r["completedOn"] <= end]
    loaded = [r for r in selected if r["metric"] == "VOLUME"]
    unloaded = [r for r in selected if r["metric"] == "REPETITIONS"]
    return {"hasRecords": bool(selected), "recordCount": len(selected),
            "completedSessions": len({r["questId"] for r in selected}),
            "loadRecordCount": len(loaded), "bodyweightRecordCount": len(unloaded),
            "maxWeightKg": _round(max(r["weightKg"] for r in loaded)) if loaded else None,
            "volumeKgReps": _round(sum(r["value"] for r in loaded)) if loaded else None,
            "bodyweightRepetitions": sum(r["value"] for r in unloaded) if unloaded else None,
            "compliance": _compliance(sessions, start, end, today, query)}


def _change(current, previous):
    if current is None or previous is None:
        return {"current": current, "previous": previous, "absolute": None, "percentage": None,
                "status": "NO_CURRENT_DATA" if current is None else "NO_PREVIOUS_DATA"}
    return {"current": current, "previous": previous, "absolute": _round(current - previous),
            "percentage": _round((current - previous) * 100 / previous) if previous else None,
            "status": "COMPARABLE" if previous else "ZERO_BASELINE"}


class AnalyticsService:
    def __init__(self, history: AnalyticsHistory, clock: Clock):
        self.history, self.clock = history, clock

    def read(self, user, query: AnalyticsQuery):
        uid(user)
        duration = (query.end - query.start).days + 1
        previous_end = query.start - timedelta(days=1)
        previous_start = query.start - timedelta(days=duration)
        comparison_mode = "EQUAL_LENGTH"
        if query.group_by == "month" and query.start.day == 1 and query.end == _period_end(query.end.replace(day=1), "month"):
            months = (query.end.year - query.start.year) * 12 + query.end.month - query.start.month + 1
            index = query.start.year * 12 + query.start.month - 1 - months
            previous_start = date(index // 12, index % 12 + 1, 1)
            comparison_mode = "CALENDAR_PERIOD"
        elif query.group_by == "week" and query.start.weekday() == 0 and query.end.weekday() == 6:
            comparison_mode = "CALENDAR_PERIOD"

        # One scoped SELECT supplies every number, chart point and history page from one snapshot.
        sessions = self.history(user, previous_start, query.end)
        if any(session.user_id != user for session in sessions):
            raise Failure(503, "Historial de estadísticas inválido")
        today = self.clock().astimezone(ZONE).date()
        records = []
        choices = {}
        choice_dates = {}
        for session in sessions:
            in_range = (session.scheduled_date is not None and query.start <= session.scheduled_date <= query.end)
            completed_on = session.completed_at.astimezone(ZONE).date() if session.completed_at else None
            in_range = in_range or completed_on is not None and query.start <= completed_on <= query.end
            for index, exercise in enumerate(session.exercises):
                if in_range:
                    key = "catalog:" + exercise.catalog_id if exercise.catalog_id else "name:" + exercise.name
                    choice = choices.setdefault(key, {"key": key, "name": exercise.name, "catalogId": exercise.catalog_id,
                                                       "historical": exercise.catalog_id is None, "metrics": set()})
                    stamp = session.completed_at.isoformat() if session.completed_at else (session.scheduled_date.isoformat() if session.scheduled_date else "")
                    if stamp >= choice_dates.get(key, ""):
                        choice["name"] = exercise.name
                        choice_dates[key] = stamp
                    if session.status == "COMPLETED":
                        choice["metrics"].add(exercise.metric)
                if session.status != "COMPLETED" or completed_on is None or not query.matches(exercise):
                    continue
                records.append({"recordId": session.quest_id + ":" + str(index), "questId": session.quest_id,
                                "exercise": exercise.name, "catalogId": exercise.catalog_id,
                                "completedAt": session.completed_at.isoformat(), "completedOn": completed_on,
                                "scheduledDate": session.scheduled_date.isoformat() if session.scheduled_date else None,
                                "sets": exercise.sets, "reps": exercise.reps, "weightKg": exercise.weight_kg,
                                "metric": exercise.metric, "value": _round(exercise.value),
                                "eligible": exercise.eligible, "onTime": session.on_time()})
        summary = _summary(records, sessions, query.start, query.end, today, query)
        previous = _summary(records, sessions, previous_start, previous_end, today, query)
        series = []
        bucket = _period_start(query.start, query.group_by)
        while bucket <= query.end:
            natural_end = _period_end(bucket, query.group_by)
            start, end = max(bucket, query.start), min(natural_end, query.end)
            series.append({"start": start.isoformat(), "end": end.isoformat(),
                           "periodStart": bucket.isoformat(), "periodEnd": natural_end.isoformat(),
                           "partial": start != bucket or end != natural_end,
                           **_summary(records, sessions, start, end, today, query)})
            bucket = natural_end + timedelta(days=1)
        current = sorted((r for r in records if query.start <= r["completedOn"] <= query.end),
                         key=lambda r: (r["completedAt"], r["questId"], r["recordId"]), reverse=True)
        items = [{**record, "completedOn": record["completedOn"].isoformat()}
                 for record in current[query.offset:query.offset + query.limit]]
        choices = [{**choice, "metrics": sorted(choice["metrics"])} for choice in choices.values()]
        choices.sort(key=lambda choice: (choice["name"], choice["key"]))
        return {"start": query.start.isoformat(), "end": query.end.isoformat(), "timeZone": ZONE.key,
                "groupBy": query.group_by, "exercise": query.exercise, "catalogId": query.catalog_id,
                "hasRecords": summary["hasRecords"], "exercises": choices,
                "summary": summary, "series": series,
                "history": {"total": len(current), "offset": query.offset, "limit": query.limit, "items": items},
                "comparison": {"mode": comparison_mode, "start": previous_start.isoformat(), "end": previous_end.isoformat(),
                               "summary": previous, "changes": {
                                   **{key: _change(summary[key], previous[key]) for key in
                                      ("maxWeightKg", "volumeKgReps", "bodyweightRepetitions")},
                                   "compliancePercentage": _change(summary["compliance"]["percentage"], previous["compliance"]["percentage"])}}}
