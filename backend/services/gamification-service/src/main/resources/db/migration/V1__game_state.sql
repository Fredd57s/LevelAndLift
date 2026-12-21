CREATE TABLE game_players (
 user_id VARCHAR(36) PRIMARY KEY,
 level INTEGER NOT NULL CHECK(level>=1 AND level<=1000000),
 xp INTEGER NOT NULL CHECK(xp>=0), hp INTEGER NOT NULL CHECK(hp BETWEEN 0 AND 100),
 rank VARCHAR(16) NOT NULL CHECK(rank IN ('NOVICE','ATHLETE','GLADIATOR')),
 total_personal_records INTEGER NOT NULL CHECK(total_personal_records>=0),
 streak_days INTEGER NOT NULL CHECK(streak_days>=0), last_workout_date DATE, last_recovery_date DATE,
 compliance_revision BIGINT NOT NULL DEFAULT 0, compliance_json TEXT NOT NULL
);
CREATE TABLE game_reservations (
 quest_id VARCHAR(36) PRIMARY KEY, user_id VARCHAR(36) NOT NULL REFERENCES game_players(user_id),
 reservation_id VARCHAR(36) NOT NULL UNIQUE,
 status VARCHAR(16) NOT NULL CHECK(status IN ('AUTHORIZED','RELEASED','SETTLED')),
 authorized_at TIMESTAMP WITH TIME ZONE NOT NULL, updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_game_reservations_pending ON game_reservations(status,updated_at);
CREATE TABLE game_rewards (
 quest_id VARCHAR(36) PRIMARY KEY, user_id VARCHAR(36) NOT NULL REFERENCES game_players(user_id),
 fingerprint CHAR(64), base_xp INTEGER NOT NULL, awarded_xp INTEGER NOT NULL,
 personal_record BOOLEAN NOT NULL, completed_at TIMESTAMP WITH TIME ZONE, revision BIGINT NOT NULL,
 migrated BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE TABLE game_missed_days (
 user_id VARCHAR(36) NOT NULL REFERENCES game_players(user_id), scheduled_date DATE NOT NULL,
 penalized BOOLEAN NOT NULL, PRIMARY KEY(user_id,scheduled_date)
);
CREATE TABLE game_records (
 user_id VARCHAR(36) NOT NULL REFERENCES game_players(user_id), exercise VARCHAR(200) NOT NULL,
 volume DOUBLE PRECISION NOT NULL CHECK(volume>=0), PRIMARY KEY(user_id,exercise)
);
CREATE TABLE game_inbox (
 event_id VARCHAR(36) PRIMARY KEY, event_type VARCHAR(64) NOT NULL, fingerprint CHAR(64) NOT NULL,
 processed_at TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE TABLE game_outbox (
 event_id VARCHAR(36) PRIMARY KEY, event_type VARCHAR(64) NOT NULL, data_json TEXT NOT NULL,
 occurred_at TIMESTAMP WITH TIME ZONE NOT NULL, published_at TIMESTAMP WITH TIME ZONE,
 attempts INTEGER NOT NULL DEFAULT 0, next_attempt_at TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_game_outbox_pending ON game_outbox(published_at,next_attempt_at);
