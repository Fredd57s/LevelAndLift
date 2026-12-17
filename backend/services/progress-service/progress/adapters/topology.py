"""Generated contract resource; backend/infrastructure/rabbitmq/events.mjs copies check detects drift."""
from pathlib import Path
import json
CONTRACT = json.loads(Path(__file__).with_name("events_topology.json").read_text(encoding="utf-8"))
SPEC = CONTRACT["consumers"]["progress-service"]
KINDS = frozenset(SPEC["bindings"])

def retry_count(headers, exchange, domain_exchange):
    if exchange == domain_exchange:
        return 0
    value = headers.get("x-event-retry-count", headers.get(SPEC["retryHeader"], 0))
    return min(CONTRACT["maxRetries"], max(0, value)) if type(value) is int else 0
