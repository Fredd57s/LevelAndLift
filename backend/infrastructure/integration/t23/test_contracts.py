"""T23: independent Python interpretation plus strict checks on this run's real-service evidence."""
import json
import os
import sys
from pathlib import Path
import pytest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[3] / "backend/services/progress-service"))
from progress.adapters.codec import decode
from progress.core.model import Session, Failure

FIXTURE = json.loads((HERE / "fixtures/mission-events.json").read_text(encoding="utf-8"))

@pytest.mark.parametrize("vector", FIXTURE["vectors"], ids=lambda v: v["name"])
def test_python_mission_facts(vector):
    body = json.dumps(vector["event"], ensure_ascii=False).encode("utf-8")
    if not vector["valid"]:
        with pytest.raises(Failure): decode(body)
        return
    event = decode(body)
    s = Session.parse(event.data, event.user_id)
    facts = {"eventId": event.event_id, "eventType": event.event_type, "userId": event.user_id,
             "questId": s.quest_id, "revision": s.revision, "scheduledDate": s.scheduled_date.isoformat(),
             "completedEpochMs": int(s.completed_at.timestamp()*1000), "baseXp": event.data["baseXp"],
             "completionRate": event.data["completionRate"],
             "exercises": [{"name": e.name, "sets": e.sets, "reps": e.reps, "weightKg": e.weight_kg} for e in s.exercises]}
    assert facts == vector["expected"]
    assert [e.eligible for e in s.exercises] == vector["eligibility"]

@pytest.fixture(scope="session")
def evidence():
    folder = os.environ.get("T23_REPORT_DIR")
    assert folder, "Run backend/infrastructure/integration/t23/verify.ps1 to generate real-service evidence"
    return Path(folder)

def report(folder, name):
    value = json.loads((folder / name).read_text(encoding="utf-8"))
    assert value["runId"] == os.environ["T23_RUN_ID"], "Stale evidence from another run"
    return value

def test_java_and_node_match_python_golden_payloads(evidence):
    expected = [{"name": v["name"], "valid": v["valid"], **({"facts": v["expected"]} if v["valid"] else {})} for v in FIXTURE["vectors"]]
    assert len(expected) == 5
    assert report(evidence, "java.json")["results"] == expected
    assert report(evidence, "node.json")["results"] == expected

def test_mission_changes_are_persisted_and_owned(evidence):
    result = report(evidence, "services.json")["cases"]["mission"]
    assert result["player"] == {"level": 2, "xp": 1500, "hp": 100, "records": 1}
    assert result["rewards"] == [1000, 1500]
    assert result["compliance"]["currentDays"] == 1
    assert result["volume"] == 1500
    assert result["alerts"] == {"MISSION": 2, "LEVEL": 1, "RECORD": 1}
    assert result["otherAccount"] == {"xp": 0, "history": 0, "notifications": 0}

def test_daily_review_and_recovery_are_persisted_once(evidence):
    result = report(evidence, "services.json")["cases"]["recovery"]
    assert result == {"missedDays": 1, "missedEvents": 1, "hpBeforeRecovery": 85,
                      "hpAfterRecovery": 100, "repeatStatus": 409, "recoveryDatePersisted": True}

def test_revoked_and_expired_sessions_fail_for_every_service(evidence):
    result = report(evidence, "services.json")["cases"]["sessions"]
    assert result["revoked"] == [401]*9
    assert result["expired"] == [401]*9
    assert result["otherAccountStatus"] == 200

def test_offline_consumer_and_redelivery_keep_one_effect(evidence):
    result = report(evidence, "services.json")["cases"]["restart"]
    assert result == {"rewards": 1, "sessions": 1, "missionAlerts": 1, "unreadAfterRestart": 0,
                      "deliveryInboxes": [1, 1, 1], "readTimestampStable": True}


def test_live_pytest_suite_completed_without_skips(evidence):
    import xml.etree.ElementTree as ET
    suites = ET.parse(evidence / 'live-pytest.xml').getroot().findall('testsuite')
    assert suites and sum(int(s.attrib['tests']) for s in suites) == 8
    assert all(int(s.attrib['failures']) == int(s.attrib['errors']) == int(s.attrib['skipped']) == 0 for s in suites)
    assert all(s.find("properties/property[@name='runId']").attrib['value'] == os.environ['T23_RUN_ID'] for s in suites)
