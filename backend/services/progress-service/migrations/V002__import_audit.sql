CREATE TABLE progress_import_runs (
 import_id UUID PRIMARY KEY, completed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 users_count INTEGER NOT NULL, sessions_count INTEGER NOT NULL, pauses_count INTEGER NOT NULL,
 reviewed_days_count INTEGER NOT NULL
);
