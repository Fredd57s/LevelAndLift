CREATE TABLE game_import_runs (
 id VARCHAR(36) PRIMARY KEY, completed_at TIMESTAMP WITH TIME ZONE NOT NULL,
 player_count INTEGER NOT NULL, reward_count INTEGER NOT NULL, reviewed_day_count INTEGER NOT NULL
);
