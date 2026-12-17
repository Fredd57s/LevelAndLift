from datetime import datetime, timezone
from uuid import uuid4
import psycopg2
from psycopg2.extras import RealDictCursor
from progress.core.model import Session, Failure, uid
from .database import PgRepository

def import_legacy(database, source_url):
    """One read-only source snapshot, one atomic destination transaction; no replayed HP penalties."""
    source = psycopg2.connect(source_url, cursor_factory=RealDictCursor, connect_timeout=3)
    try:
        source.set_session(readonly=True, isolation_level="REPEATABLE READ", autocommit=False)
        with source.cursor() as cursor, database.connection() as target:
            cursor.execute("SELECT id,streak_days FROM players ORDER BY id")
            owners = cursor.fetchall()
            for row in owners:
                owner = uid(row["id"])
                repo = PgRepository(target, owner)
                repo.execute("INSERT INTO progress_users(user_id,best_days) VALUES(%s,%s) ON CONFLICT DO NOTHING", (owner, row["streak_days"] or 0))
                repo.one("SELECT user_id FROM progress_users WHERE user_id=%s FOR UPDATE", (owner,))
            cursor.execute("SELECT * FROM routine_quests ORDER BY id")
            sessions = cursor.fetchall()
            reviewed = set()
            for row in sessions:
                owner, quest = uid(row["owner_id"]), uid(row["id"])
                repo = PgRepository(target, owner)
                if repo.state() is None:
                    raise Failure(409, "Sesión histórica sin jugador")
                cursor.execute("SELECT * FROM quest_exercises WHERE quest_id=%s ORDER BY exercise_order", (quest,))
                exercises = [{"name": e["exercise_name"], "sets": e["completed_sets"], "reps": e["completed_reps"],
                              "weightKg": e["completed_weight_kg"], "targetSets": e["target_sets"]} for e in cursor.fetchall()]
                payload = {"questId": quest, "revision": 0, "scheduledDate": row["scheduled_date"].isoformat() if row["scheduled_date"] else None,
                           "originalScheduledDate": row["original_scheduled_date"].isoformat() if row["original_scheduled_date"] else None,
                           "status": row["status"] or "PENDING", "title": row["name"],
                           "completedAt": row["completed_at"].isoformat() if row["completed_at"] else None,
                           "exercises": exercises}
                session = Session.parse(payload, owner)
                previous = repo.session(quest)
                if previous is not None and previous != session:
                    raise Failure(409, "Importación difiere de una proyección existente")
                if previous is None:
                    repo.put_session(session)
                if row["inactivity_reviewed"] and session.scheduled_date:
                    repo.mark_reviewed(session.scheduled_date, "MIGRATED")
                    reviewed.add((owner, session.scheduled_date))
            cursor.execute("SELECT * FROM training_pauses ORDER BY id")
            pauses = cursor.fetchall()
            for row in pauses:
                owner = uid(row["owner_id"])
                repo = PgRepository(target, owner)
                value = {"id": uid(row["id"]), "ownerId": owner, "start": row["start_date"].isoformat(),
                         "end": row["end_date"].isoformat() if row["end_date"] else None,
                         "reason": row["reason"], "resumedOn": None, "updatedAt": "1970-01-01T00:00:00+00:00"}
                previous = repo.pause(value["id"])
                if previous is not None and previous != value:
                    raise Failure(409, "Pausa importada con cambios incompatibles")
                if previous is None:
                    repo.put_pause(value)
            with target.cursor() as audit:
                audit.execute("INSERT INTO progress_import_runs(import_id,users_count,sessions_count,pauses_count,reviewed_days_count) VALUES(%s,%s,%s,%s,%s)",
                              (str(uuid4()), len(owners), len(sessions), len(pauses), len(reviewed)))
            return {"users": len(owners), "sessions": len(sessions), "pauses": len(pauses), "reviewedDays": len(reviewed)}
    finally:
        source.rollback()
        source.close()
