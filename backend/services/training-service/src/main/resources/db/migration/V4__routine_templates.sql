CREATE TABLE routine_templates (
    id varchar(36) PRIMARY KEY,
    owner_id varchar(255) NOT NULL,
    title varchar(120) NOT NULL,
    exercises text NOT NULL,
    version bigint NOT NULL CHECK (version >= 1)
);

CREATE INDEX routine_templates_owner ON routine_templates (owner_id, title, id);
