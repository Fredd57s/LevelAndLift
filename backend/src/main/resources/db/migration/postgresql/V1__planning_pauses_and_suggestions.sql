-- Additive upgrade of the existing Level & Lift database. No training rows are deleted.
CREATE TABLE IF NOT EXISTS training_plans (
    id varchar(255) PRIMARY KEY,
    owner_id varchar(255) NOT NULL,
    request_key varchar(100) NOT NULL,
    fingerprint varchar(64) NOT NULL,
    start_date date,
    end_date date,
    interval_weeks integer NOT NULL,
    weekdays varchar(255),
    CONSTRAINT uq_plan_request UNIQUE (owner_id, request_key)
);
CREATE TABLE IF NOT EXISTS training_pauses (
    id varchar(255) PRIMARY KEY,
    owner_id varchar(255) NOT NULL,
    start_date date,
    end_date date,
    reason varchar(255)
);
CREATE INDEX IF NOT EXISTS idx_pause_owner ON training_pauses(owner_id);
CREATE TABLE IF NOT EXISTS training_suggestions (
    id varchar(255) PRIMARY KEY,
    owner_id varchar(255) NOT NULL,
    quest_id varchar(255),
    fingerprint varchar(64),
    title varchar(255),
    recommendation text,
    created_at timestamptz
);
CREATE INDEX IF NOT EXISTS idx_suggestion_owner_date ON training_suggestions(owner_id, created_at);
ALTER TABLE IF EXISTS routine_quests ADD COLUMN IF NOT EXISTS plan_id varchar(255);
ALTER TABLE IF EXISTS routine_quests ADD COLUMN IF NOT EXISTS original_scheduled_date date;
-- Hibernate's previous enum CHECK must allow the two new session states.
DO $$
DECLARE constraint_name text;
BEGIN
    IF to_regclass('routine_quests') IS NOT NULL THEN
        FOR constraint_name IN
            SELECT conname FROM pg_constraint
            WHERE conrelid='routine_quests'::regclass AND contype='c'
              AND pg_get_constraintdef(oid) ~ '\mstatus\M'
        LOOP
            EXECUTE format('ALTER TABLE routine_quests DROP CONSTRAINT %I', constraint_name);
        END LOOP;
        ALTER TABLE routine_quests ADD CONSTRAINT ck_routine_status
            CHECK (status IN ('PENDING','IN_PROGRESS','COMPLETED','PARTIAL','FAILED','PAUSED','CANCELLED'));
    END IF;
END $$;
