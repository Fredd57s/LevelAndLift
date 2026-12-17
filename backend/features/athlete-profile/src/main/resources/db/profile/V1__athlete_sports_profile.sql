CREATE TABLE athlete_sports_profiles (
    owner_id VARCHAR(36) PRIMARY KEY,
    version BIGINT NOT NULL DEFAULT 0 CHECK (version >= 0),
    goal VARCHAR(24) CHECK (goal IN ('GENERAL_FITNESS','STRENGTH','MUSCLE_GAIN','ENDURANCE','MOBILITY')),
    experience VARCHAR(16) CHECK (experience IN ('BEGINNER','INTERMEDIATE','ADVANCED')),
    available_days TEXT NOT NULL DEFAULT '[]',
    minutes_per_session INTEGER CHECK (minutes_per_session BETWEEN 10 AND 180),
    equipment TEXT NOT NULL DEFAULT '[]',
    shared_fields TEXT NOT NULL DEFAULT '[]',
    updated_at TIMESTAMP WITH TIME ZONE
);
