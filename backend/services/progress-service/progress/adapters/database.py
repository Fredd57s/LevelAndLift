from contextlib import contextmanager
from pathlib import Path
from datetime import datetime, timezone
import hashlib
import psycopg2
from psycopg2.extras import RealDictCursor, Json
from psycopg2.pool import ThreadedConnectionPool
from progress.core.model import Session, Failure, uid, ZONE

class Database:
    def __init__(self, url: str):
        # Lazy pool: imports and pure unit tests do not open a database connection.
        self.url = url
        self.pool = None

    def open(self):
        self.pool = ThreadedConnectionPool(1, 12, self.url, connect_timeout=3,
                                          options="-c statement_timeout=10000 -c lock_timeout=5000",
                                          cursor_factory=RealDictCursor)

    def close(self):
        if self.pool:
            self.pool.closeall()
            self.pool = None

    @contextmanager
    def connection(self):
        if self.pool is None:
            raise Failure(503, "Persistencia no inicializada")
        conn = self.pool.getconn()
        try:
            with conn:
                yield conn
        finally:
            self.pool.putconn(conn, close=bool(conn.closed))

    @contextmanager
    def uow(self, user: str):
        uid(user)
        with self.connection() as conn:
            with conn.cursor() as cur:
                cur.execute("INSERT INTO progress_users(user_id) VALUES(%s) ON CONFLICT DO NOTHING", (user,))
                cur.execute("SELECT user_id FROM progress_users WHERE user_id=%s FOR UPDATE", (user,))
            yield PgRepository(conn, user)

    def history(self, user, start, end):
        uid(user)
        with self.connection() as conn, conn.cursor() as cur:
            cur.execute("""SELECT snapshot FROM progress_sessions WHERE user_id=%s AND
                (scheduled_date BETWEEN %s AND %s OR completed_date BETWEEN %s AND %s)
                ORDER BY quest_id LIMIT 10001""", (user, start, end, start, end))
            rows = cur.fetchall()
            if len(rows) > 10000:
                raise Failure(400, "Demasiadas sesiones para este rango; selecciona un periodo menor")
            return [Session.parse(row["snapshot"], user) for row in rows]

    def users(self):
        with self.connection() as conn, conn.cursor() as cur:
            cur.execute("SELECT user_id FROM progress_users ORDER BY user_id")
            return [str(r["user_id"]) for r in cur.fetchall()]

    def health(self):
        with self.connection() as conn, conn.cursor() as cur:
            cur.execute("SELECT completed_date FROM progress_sessions WHERE FALSE")
            for table in ("progress_users", "progress_sessions", "progress_pauses", "progress_inbox",
                          "progress_outbox", "progress_reviewed_days", "progress_alerts"):
                cur.execute(f"SELECT 1 FROM {table} WHERE FALSE")

class PgRepository:
    def __init__(self, conn, user):
        self.conn, self.user = conn, user

    def one(self, sql, args=()):
        with self.conn.cursor() as cur:
            cur.execute(sql, args)
            return cur.fetchone()

    def all(self, sql, args=()):
        with self.conn.cursor() as cur:
            cur.execute(sql, args)
            return cur.fetchall()

    def execute(self, sql, args=()):
        with self.conn.cursor() as cur:
            cur.execute(sql, args)
            return cur.rowcount

    def seen(self, event_id):
        row = self.one("SELECT fingerprint FROM progress_inbox WHERE event_id=%s", (event_id,))
        return row["fingerprint"] if row else None

    def mark_seen(self, event):
        self.execute("INSERT INTO progress_inbox(event_id,event_type,fingerprint) VALUES(%s,%s,%s)",
                     (event.event_id, event.event_type, event.digest))

    def session(self, quest):
        row = self.one("SELECT snapshot FROM progress_sessions WHERE quest_id=%s", (quest,))
        return Session.parse(row["snapshot"], row["snapshot"]["userId"]) if row else None

    def sessions(self):
        return [Session.parse(row["snapshot"], self.user) for row in
                self.all("SELECT snapshot FROM progress_sessions WHERE user_id=%s ORDER BY quest_id", (self.user,))]

    def put_session(self, session):
        if session.user_id != self.user:
            raise Failure(409, "Proyección de otro usuario")
        changed = self.execute("""INSERT INTO progress_sessions(quest_id,user_id,revision,scheduled_date,status,snapshot,completed_date)
            VALUES(%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(quest_id) DO UPDATE SET
            revision=EXCLUDED.revision,scheduled_date=EXCLUDED.scheduled_date,status=EXCLUDED.status,snapshot=EXCLUDED.snapshot,completed_date=EXCLUDED.completed_date
            WHERE progress_sessions.user_id=EXCLUDED.user_id""",
            (session.quest_id, session.user_id, session.revision, session.scheduled_date, session.status, Json(session.wire()),
             session.completed_at.astimezone(ZONE).date() if session.completed_at else None))
        if changed != 1:
            raise Failure(409, "Misión de otro usuario")

    def pause(self, pause_id):
        row = self.one("SELECT snapshot FROM progress_pauses WHERE pause_id=%s", (pause_id,))
        return row["snapshot"] if row else None

    def put_pause(self, pause):
        changed = self.execute("""INSERT INTO progress_pauses(pause_id,user_id,snapshot) VALUES(%s,%s,%s)
            ON CONFLICT(pause_id) DO UPDATE SET snapshot=EXCLUDED.snapshot
            WHERE progress_pauses.user_id=EXCLUDED.user_id""", (pause["id"], self.user, Json(pause)))
        if changed != 1:
            raise Failure(409, "Pausa de otro usuario")

    def pauses(self):
        return [r["snapshot"] for r in self.all("SELECT snapshot FROM progress_pauses WHERE user_id=%s ORDER BY pause_id", (self.user,))]

    def state(self):
        return self.one("SELECT * FROM progress_users WHERE user_id=%s", (self.user,))

    def save_summary(self, summary, today, revision):
        self.execute("""UPDATE progress_users SET summary=%s,summary_day=%s,revision=%s,
            best_days=GREATEST(best_days,%s),best_weeks=GREATEST(best_weeks,%s) WHERE user_id=%s""",
            (Json(summary), today, revision, summary["bestDays"], summary["bestWeeks"], self.user))

    def reviewed(self, day):
        return self.one("SELECT 1 FROM progress_reviewed_days WHERE user_id=%s AND scheduled_date=%s", (self.user, day)) is not None

    def mark_reviewed(self, day, result):
        self.execute("INSERT INTO progress_reviewed_days(user_id,scheduled_date,result) VALUES(%s,%s,%s) ON CONFLICT DO NOTHING",
                     (self.user, day, result))

    def mark_alert(self, exercise, week):
        return self.execute("INSERT INTO progress_alerts(user_id,exercise,week_start) VALUES(%s,%s,%s) ON CONFLICT DO NOTHING",
                            (self.user, exercise, week)) == 1

    def emit(self, event_id, event_type, occurred_at, data):
        self.execute("INSERT INTO progress_outbox(event_id,event_type,occurred_at,data) VALUES(%s,%s,%s,%s) ON CONFLICT DO NOTHING",
                     (event_id, event_type, occurred_at, Json(data)))

    def cached_suggestions(self):
        return self.state()["cached_suggestions"]

    def cache_suggestions(self, suggestions):
        self.execute("UPDATE progress_users SET cached_suggestions=%s WHERE user_id=%s", (Json(suggestions), self.user))


def migrate(url: str, target: int | None = None, directory: Path | None = None):
    """Versioned, checksummed transactional migrations. No baseline or destructive clean."""
    directory = directory or Path(__file__).resolve().parents[2] / "migrations"
    with psycopg2.connect(url, connect_timeout=3) as conn, conn.cursor() as cur:
        cur.execute("SELECT pg_advisory_xact_lock(150015)")
        cur.execute("CREATE TABLE IF NOT EXISTS progress_schema_history(version INT PRIMARY KEY, checksum CHAR(64) NOT NULL, installed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP)")
        cur.execute("SELECT version,checksum FROM progress_schema_history ORDER BY version")
        applied = dict(cur.fetchall())
        scripts = {int(p.name[1:4]): p for p in directory.glob("V[0-9][0-9][0-9]__*.sql")}
        if set(applied) - set(scripts):
            raise RuntimeError("La base contiene migraciones desconocidas")
        for version, path in sorted(scripts.items()):
            raw = path.read_text(encoding="utf-8").replace("\r\n", "\n").encode("utf-8")
            digest = hashlib.sha256(raw).hexdigest()
            if version in applied:
                if applied[version] != digest:
                    raise RuntimeError("Checksum de migración modificado")
            elif target is None or version <= target:
                cur.execute(raw.decode("utf-8"))
                cur.execute("INSERT INTO progress_schema_history(version,checksum) VALUES(%s,%s)", (version, digest))
