ALTER TABLE ai_conversations ADD COLUMN profile_revision BIGINT NOT NULL DEFAULT 0 CHECK (profile_revision >= 0);
