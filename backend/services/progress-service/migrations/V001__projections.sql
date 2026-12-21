CREATE TABLE progress_users (
 user_id VARCHAR(36) PRIMARY KEY, revision BIGINT NOT NULL DEFAULT 0 CHECK(revision>=0),
 summary JSONB, summary_day DATE, best_days INTEGER NOT NULL DEFAULT 0,
 best_weeks INTEGER NOT NULL DEFAULT 0, cached_suggestions JSONB NOT NULL DEFAULT '[]'
);
CREATE TABLE progress_sessions (
 quest_id VARCHAR(36) PRIMARY KEY, user_id VARCHAR(36) NOT NULL REFERENCES progress_users(user_id),
 revision BIGINT NOT NULL CHECK(revision>=0), scheduled_date DATE, status VARCHAR(16) NOT NULL,
 snapshot JSONB NOT NULL, CONSTRAINT ck_progress_status CHECK(status IN
 ('PENDING','IN_PROGRESS','PARTIAL','FAILED','COMPLETED','PAUSED','CANCELLED'))
);
CREATE INDEX idx_progress_sessions_owner_day ON progress_sessions(user_id,scheduled_date);
CREATE TABLE progress_pauses (
 pause_id VARCHAR(36) PRIMARY KEY, user_id VARCHAR(36) NOT NULL REFERENCES progress_users(user_id), snapshot JSONB NOT NULL
);
CREATE TABLE progress_inbox (
 event_id UUID PRIMARY KEY, fingerprint CHAR(64) NOT NULL, event_type VARCHAR(64) NOT NULL,
 processed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE progress_reviewed_days (
 user_id VARCHAR(36) NOT NULL REFERENCES progress_users(user_id), scheduled_date DATE NOT NULL,
 result VARCHAR(16) NOT NULL CHECK(result IN ('MISSED','NEUTRAL','MIGRATED')),
 PRIMARY KEY(user_id,scheduled_date)
);
CREATE TABLE progress_alerts (
 user_id VARCHAR(36) NOT NULL REFERENCES progress_users(user_id), exercise VARCHAR(200) NOT NULL,
 week_start DATE NOT NULL, PRIMARY KEY(user_id,exercise,week_start)
);
CREATE TABLE progress_outbox (
 event_id UUID PRIMARY KEY, event_type VARCHAR(64) NOT NULL, occurred_at TIMESTAMPTZ NOT NULL,
 data JSONB NOT NULL, published_at TIMESTAMPTZ, attempts INTEGER NOT NULL DEFAULT 0,
 next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX idx_progress_outbox_pending ON progress_outbox(published_at,next_attempt_at);
