from dataclasses import dataclass
import os
from progress.core.model import Failure

def flag(name, default=True):
    value = os.environ.get(name, str(default)).lower()
    if value not in {"true", "false"}:
        raise ValueError(f"{name} debe ser true o false")
    return value == "true"

@dataclass(frozen=True)
class Settings:
    database_url: str
    migration_url: str
    auth_url: str
    training_url: str
    ai_url: str
    secret: str
    messaging: bool
    daily: bool
    run_migrations: bool
    broker_host: str
    broker_port: int
    broker_user: str
    broker_password: str
    broker_vhost: str
    broker_exchange: str

    @classmethod
    def load(cls):
        db = os.environ.get("PROGRESS_DATABASE_URL", "")
        if not db:
            raise ValueError("Configura PROGRESS_DATABASE_URL")
        return cls(db, os.environ.get("PROGRESS_MIGRATION_DATABASE_URL") or db,
                   os.environ.get("AUTH_URL", "http://auth-service:8081").rstrip("/"),
                   os.environ.get("TRAINING_URL", "http://training-service:8082").rstrip("/"),
                   os.environ.get("AI_URL", "http://ai-service:8085").rstrip("/"),
                   os.environ.get("PROGRESS_INTERNAL_TOKEN") or os.environ.get("GAMIFICATION_INTERNAL_TOKEN", ""),
                   flag("PROGRESS_MESSAGING_ENABLED"), flag("PROGRESS_DAILY_ENABLED"), flag("PROGRESS_RUN_MIGRATIONS", False),
                   os.environ.get("RABBITMQ_HOST", "localhost"), int(os.environ.get("RABBITMQ_PORT", "5672")),
                   os.environ.get("RABBITMQ_USER", ""), os.environ.get("RABBITMQ_PASSWORD", ""),
                   os.environ.get("RABBITMQ_VHOST", "levelandlift"), os.environ.get("RABBITMQ_EXCHANGE", "levelandlift.events"))
