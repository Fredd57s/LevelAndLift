from collections import defaultdict
from datetime import date, timedelta
from .model import Session, Compliance, NEUTRAL, ZONE, monday


def compliance(sessions: list[Session], today: date, best_days=0, best_weeks=0) -> Compliance:
    """Port of ComplianceStreak.calculate: only scheduled, non-excused days count."""
    days = defaultdict(list)
    for s in sessions:
        if s.scheduled_date is not None and s.status not in NEUTRAL:
            days[s.scheduled_date].append(s)
    current, best = 0, best_days
    for d, items in sorted(days.items()):
        if d > today:
            break
        if all(s.on_time() for s in items):
            current += 1
            best = max(best, current)
        elif d < today:
            current = 0
    this_week = monday(today)
    weeks = defaultdict(list)
    for d, items in days.items():
        weeks[monday(d)].extend(items)
    current_weeks, best_weeks = 0, best_weeks
    for w, items in sorted(weeks.items()):
        if w > this_week:
            break
        if all(s.scheduled_date <= today and s.on_time() for s in items):
            current_weeks += 1
            best_weeks = max(best_weeks, current_weeks)
        elif w < this_week:
            current_weeks = 0
    in_week = lambda d: d is not None and this_week <= d < this_week + timedelta(days=7)
    planned = {d: xs for d, xs in days.items() if in_week(d)}
    done = sum(d <= today and all(s.on_time() for s in xs) for d, xs in planned.items())
    return Compliance(current, best, current_weeks, best_weeks, done, len(planned),
                      sum(in_week(s.scheduled_date) and s.status == "PAUSED" for s in sessions),
                      sum(in_week(s.scheduled_date) and s.original_date is not None and s.scheduled_date != s.original_date for s in sessions))


def stagnation(sessions: list[Session], today: date) -> list[dict]:
    """Three previous calendar weeks; incomplete or mixed-unit weeks cannot establish stagnation."""
    current = monday(today)
    wanted = [current - timedelta(weeks=i) for i in (3, 2, 1)]
    comparable = {w: True for w in wanted}
    volumes = defaultdict(lambda: defaultdict(lambda: defaultdict(float)))
    for s in sessions:
        scheduled = s.scheduled_date or (s.completed_at.astimezone(ZONE).date() if s.completed_at else None)
        if scheduled is not None and monday(scheduled) in comparable and s.status not in NEUTRAL and not s.on_time():
            comparable[monday(scheduled)] = False
        if s.status != "COMPLETED" or s.completed_at is None:
            continue
        week = monday(s.completed_at.astimezone(ZONE).date())
        if week not in comparable:
            continue
        for e in s.exercises:
            if e.eligible and e.value > 0:
                volumes[e.name][week][e.metric] += e.value
    result = []
    for name, weeks in sorted(volumes.items()):
        if not all(comparable[w] and len(weeks[w]) == 1 for w in wanted):
            continue
        modes = [next(iter(weeks[w])) for w in wanted]
        if len(set(modes)) != 1:
            continue
        values = [weeks[w][modes[0]] for w in wanted]
        variations = [(b-a)/a for a, b in zip(values, values[1:])]
        if all(v <= .02 + 1e-12 for v in variations):
            result.append({"exercise": name, "metric": modes[0], "weekStart": current.isoformat(),
                           "weeks": [{"weekStart": w.isoformat(), "value": v} for w, v in zip(wanted, values)]})
    return result
