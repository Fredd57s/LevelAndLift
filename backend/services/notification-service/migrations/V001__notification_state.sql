CREATE TABLE notification_users (
 user_id VARCHAR(36) PRIMARY KEY, preferences JSONB NOT NULL, legacy_cutoff TIMESTAMPTZ
);
CREATE TABLE notification_messages (
 id VARCHAR(255) PRIMARY KEY, owner_id VARCHAR(36) NOT NULL REFERENCES notification_users(user_id),
 type VARCHAR(16) NOT NULL CHECK(type IN ('LEGACY','MISSION','LEVEL','RECORD','STAGNATION','REMINDER')),
 message VARCHAR(4000) NOT NULL, created_at TIMESTAMPTZ, is_read BOOLEAN NOT NULL DEFAULT FALSE,
 read_at TIMESTAMPTZ, quest_id VARCHAR(36), dedupe_key TEXT NOT NULL,
 UNIQUE(owner_id,dedupe_key)
);
CREATE INDEX idx_notifications_owner_time ON notification_messages(owner_id,created_at DESC,id DESC);
CREATE INDEX idx_notifications_unread ON notification_messages(owner_id) WHERE NOT is_read;
CREATE TABLE notification_sessions (
 quest_id VARCHAR(36) PRIMARY KEY, owner_id VARCHAR(36) NOT NULL REFERENCES notification_users(user_id),
 revision BIGINT NOT NULL CHECK(revision>=0), snapshot JSONB NOT NULL
);
CREATE INDEX idx_notification_sessions_owner ON notification_sessions(owner_id);
CREATE TABLE notification_inbox (
 event_id UUID PRIMARY KEY, event_type VARCHAR(64) NOT NULL, fingerprint CHAR(64) NOT NULL,
 processed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE notification_effects (
 owner_id VARCHAR(36) NOT NULL REFERENCES notification_users(user_id), business_key TEXT NOT NULL,
 fingerprint CHAR(64) NOT NULL, PRIMARY KEY(owner_id,business_key)
);
CREATE TABLE notification_reminders (
 id UUID PRIMARY KEY, owner_id VARCHAR(36) NOT NULL REFERENCES notification_users(user_id),
 quest_id VARCHAR(36) NOT NULL REFERENCES notification_sessions(quest_id), scheduled_date DATE NOT NULL,
 source_revision BIGINT NOT NULL, due_at TIMESTAMPTZ NOT NULL,
 status VARCHAR(16) NOT NULL CHECK(status IN ('PENDING','CANCELLED','SENT','EXPIRED')),
 attempts INTEGER NOT NULL DEFAULT 0, next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 UNIQUE(quest_id,scheduled_date)
);
CREATE INDEX idx_notification_jobs_due ON notification_reminders(status,next_attempt_at,due_at);
