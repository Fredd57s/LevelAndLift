CREATE TABLE ai_conversations (
    id uuid PRIMARY KEY,
    owner_id uuid NOT NULL,
    title varchar(80) NOT NULL,
    messages jsonb NOT NULL,
    version integer NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at timestamptz NOT NULL,
    updated_at timestamptz NOT NULL
);
CREATE INDEX conversation_owner ON ai_conversations(owner_id, updated_at DESC, id);

CREATE TABLE training_suggestions (
    id uuid PRIMARY KEY,
    owner_id uuid NOT NULL,
    quest_id varchar(255),
    fingerprint varchar(64) NOT NULL,
    title varchar(255) NOT NULL,
    recommendation varchar(4000) NOT NULL,
    created_at timestamptz NOT NULL,
    local_day date NOT NULL,
    UNIQUE(owner_id, local_day, fingerprint)
);
