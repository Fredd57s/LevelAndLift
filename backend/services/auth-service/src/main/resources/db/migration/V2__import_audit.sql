CREATE TABLE auth_import_runs (
    id VARCHAR(36) PRIMARY KEY,
    completed_at TIMESTAMP WITH TIME ZONE NOT NULL,
    source_count INTEGER NOT NULL,
    inserted_count INTEGER NOT NULL,
    skipped_count INTEGER NOT NULL
);
