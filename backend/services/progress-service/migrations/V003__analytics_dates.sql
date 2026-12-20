ALTER TABLE progress_sessions ADD COLUMN completed_date DATE;
UPDATE progress_sessions SET completed_date =
    ((snapshot->>'completedAt')::TIMESTAMPTZ AT TIME ZONE 'America/Guayaquil')::DATE
    WHERE snapshot->>'completedAt' IS NOT NULL;
CREATE INDEX idx_progress_sessions_owner_completed ON progress_sessions(user_id,completed_date);
