CREATE TABLE game_achievements (
 id VARCHAR(36) PRIMARY KEY,
 user_id VARCHAR(36) NOT NULL REFERENCES game_players(user_id),
 code VARCHAR(32) NOT NULL CHECK (code IN ('FIRST_MISSION','FIRST_RECORD','CONSISTENCY_7','COMEBACK')),
 unlocked_at TIMESTAMP WITH TIME ZONE NOT NULL,
 evidence VARCHAR(100) NOT NULL,
 UNIQUE(user_id,code)
);
CREATE TABLE game_achievement_pauses (
 user_id VARCHAR(36) NOT NULL REFERENCES game_players(user_id),
 pause_id VARCHAR(36) NOT NULL,
 start_date DATE, end_date DATE, paused_at TIMESTAMP WITH TIME ZONE,
 resumed_on DATE, resumed_at TIMESTAMP WITH TIME ZONE,
 PRIMARY KEY(user_id,pause_id),
 CHECK (end_date IS NULL OR end_date>=start_date),
 CHECK ((start_date IS NULL)=(paused_at IS NULL)),
 CHECK ((resumed_on IS NULL)=(resumed_at IS NULL))
);
CREATE INDEX idx_game_rewards_achievements ON game_rewards(user_id,completed_at);
