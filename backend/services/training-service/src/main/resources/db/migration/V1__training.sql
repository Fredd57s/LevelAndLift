CREATE TABLE training_plans (
 id varchar(255) PRIMARY KEY, owner_id varchar(255) NOT NULL,
 request_key varchar(100) NOT NULL, fingerprint varchar(64) NOT NULL,
 start_date date, end_date date, interval_weeks integer NOT NULL, weekdays varchar(255),
 UNIQUE(owner_id,request_key)
);
CREATE TABLE training_pauses (
 id varchar(255) PRIMARY KEY, owner_id varchar(255) NOT NULL,
 start_date date NOT NULL, end_date date, reason varchar(255)
);
CREATE INDEX pause_owner ON training_pauses(owner_id,end_date);
CREATE TABLE routine_quests (
 id varchar(255) PRIMARY KEY, owner_id varchar(255) NOT NULL, plan_id varchar(255),
 name varchar(255) NOT NULL, base_xp integer NOT NULL, status varchar(40),
 scheduled_date date, original_scheduled_date date, completed_at timestamp with time zone,
 inactivity_reviewed boolean DEFAULT false, revision bigint NOT NULL DEFAULT 0,
 previous_status varchar(40)
);
CREATE INDEX quest_calendar ON routine_quests(owner_id,scheduled_date,status);
CREATE TABLE quest_exercises (
 quest_id varchar(255) REFERENCES routine_quests(id), exercise_order integer NOT NULL,
 exercise_id varchar(255) NOT NULL, exercise_name varchar(255) NOT NULL,
 target_sets integer NOT NULL, target_reps integer NOT NULL, target_weight_kg double precision NOT NULL,
 completed_sets integer NOT NULL, completed_reps integer NOT NULL, completed_weight_kg double precision NOT NULL,
 PRIMARY KEY(quest_id,exercise_order), UNIQUE(quest_id,exercise_id)
);
CREATE TABLE training_locks (owner_id varchar(255) PRIMARY KEY);
CREATE TABLE training_outbox (
 event_id varchar(36) PRIMARY KEY, event_type varchar(80) NOT NULL,
 occurred_at timestamp with time zone NOT NULL, payload text NOT NULL, published_at timestamp with time zone
);
CREATE INDEX pending_events ON training_outbox(published_at,occurred_at);
