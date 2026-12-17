ALTER TABLE training_outbox ADD COLUMN IF NOT EXISTS attempts integer NOT NULL DEFAULT 0;
ALTER TABLE training_outbox ADD COLUMN IF NOT EXISTS next_attempt_at timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE training_outbox ADD COLUMN IF NOT EXISTS last_error varchar(40);

CREATE INDEX IF NOT EXISTS training_outbox_dispatch_idx
    ON training_outbox (published_at, next_attempt_at, occurred_at, event_id);
DROP INDEX IF EXISTS pending_events;
