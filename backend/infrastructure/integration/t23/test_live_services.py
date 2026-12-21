"""Read the real four-service fixture while its databases and Gateway are alive."""
import json
import os
from urllib.parse import urlsplit
import httpx
import psycopg2
from psycopg2.extras import RealDictCursor
import pytest

@pytest.fixture(scope="session", autouse=True)
def isolated_fixture(record_testsuite_property):
    if os.environ.get("T23_ENABLED") != "true":
        raise RuntimeError("Use the isolated T23 verifier")
    for kind, expected in [("AUTH","/auth16_test"),("GAME","/game16_test"),("PROGRESS","/progress16_test")]:
        if urlsplit(os.environ["NOTIF_TEST_"+kind+"_DB_URL"]).path != expected:
            raise RuntimeError("Refusing a non-test database")
    record_testsuite_property("runId",os.environ["T23_RUN_ID"])

@pytest.fixture(scope="session")
def databases():
    connections={kind:psycopg2.connect(os.environ[key],cursor_factory=RealDictCursor)
      for kind,key in [("auth","NOTIF_TEST_AUTH_DB_URL"),("game","NOTIF_TEST_GAME_DB_URL"),
                       ("progress","NOTIF_TEST_PROGRESS_DB_URL"),("notification","NOTIF_TEST_DB_URL")]}
    for connection in connections.values(): connection.set_session(readonly=True,autocommit=True)
    yield connections
    for connection in connections.values(): connection.close()

def rows(databases,kind,query,args):
    with databases[kind].cursor() as cursor:
        cursor.execute(query,args)
        return cursor.fetchall()

def get(path,token):
    return httpx.get(os.environ["T23_GATEWAY_URL"]+path,
      headers={"Authorization":"Bearer "+token,"X-User-Id":os.environ["T23_OTHER_USER"]},timeout=15)

def test_player_http_matches_persisted_reward_and_record(databases):
    owner=os.environ["T23_LIVE_USER"]
    player=rows(databases,"game","SELECT level,xp,hp,total_personal_records FROM game_players WHERE user_id=%s",(owner,))[0]
    assert dict(player)=={"level":2,"xp":1500,"hp":100,"total_personal_records":1}
    response=get("/api/player/stats",os.environ["T23_LIVE_TOKEN"])
    assert response.status_code==200
    assert response.json()["userId"]==owner
    for key in ("level","xp","hp"): assert response.json()[key]==player[key]
    rewards=rows(databases,"game","SELECT awarded_xp FROM game_rewards WHERE user_id=%s ORDER BY awarded_xp",(owner,))
    assert [row["awarded_xp"] for row in rewards]==[1000,1500]
    record=rows(databases,"game","SELECT volume FROM game_records WHERE user_id=%s AND exercise='squat'",(owner,))[0]
    assert record["volume"]==900

def test_progress_http_matches_sql_and_known_history(databases):
    owner=os.environ["T23_LIVE_USER"]
    stored=rows(databases,"progress","SELECT summary FROM progress_users WHERE user_id=%s",(owner,))[0]["summary"]
    response=get("/api/progression",os.environ["T23_LIVE_TOKEN"])
    assert response.status_code==200
    assert response.json()["compliance"]==stored
    assert stored["currentDays"]==1
    day=os.environ["T23_DAY"]
    history=get(f"/api/progression/analytics?start={day}&end={day}",os.environ["T23_LIVE_TOKEN"])
    assert history.status_code==200
    assert history.json()["summary"]["volumeKgReps"]==1500
    assert history.json()["history"]["total"]==2
    assert sum(point["volumeKgReps"] or 0 for point in history.json()["series"])==1500

def test_actual_java_and_python_outboxes_reach_their_consumers(databases):
    owner=os.environ["T23_LIVE_USER"]
    produced=rows(databases,"game","SELECT event_id,data_json FROM game_outbox WHERE data_json::jsonb->>'userId'=%s",(owner,))
    assert len(produced)==2
    for event in produced:
        assert json.loads(event["data_json"])["userId"]==owner
        consumed=rows(databases,"notification","SELECT event_id FROM notification_inbox WHERE event_id=%s",(event["event_id"],))
        assert len(consumed)==1
    projected=rows(databases,"progress","SELECT event_id,data FROM progress_outbox WHERE event_type='progress.compliance' AND data->>'userId'=%s",(owner,))
    assert projected
    for event in projected:
        assert event["data"]["userId"]==owner
        assert len(rows(databases,"game","SELECT event_id FROM game_inbox WHERE event_id=%s",(str(event["event_id"]),)))==1
    registration=rows(databases,"auth","SELECT event_id FROM auth_outbox WHERE user_id=%s",(owner,))
    assert len(registration)==1
    assert len(rows(databases,"game","SELECT event_id FROM game_inbox WHERE event_id=%s",(registration[0]["event_id"],)))==1

def test_notifications_http_and_sql_have_unique_business_effects(databases):
    owner=os.environ["T23_LIVE_USER"]
    messages=rows(databases,"notification","SELECT type,COUNT(*) AS n FROM notification_messages WHERE owner_id=%s GROUP BY type",(owner,))
    assert {row["type"]:row["n"] for row in messages}=={"MISSION":2,"LEVEL":1,"RECORD":1}
    response=get("/api/notifications",os.environ["T23_LIVE_TOKEN"])
    assert response.status_code==200
    assert len(response.json())==4
    assert all(message["ownerId"]==owner for message in response.json())

def test_other_account_cannot_select_the_athlete():
    other=os.environ["T23_OTHER_USER"];owner=os.environ["T23_LIVE_USER"];token=os.environ["T23_OTHER_TOKEN"]
    stats=get("/api/player/stats?userId="+owner,token)
    assert stats.status_code==200
    assert stats.json()["userId"]==other
    assert stats.json()["xp"]==0
    inbox=get("/api/notifications?userId="+owner,token)
    assert inbox.status_code==200
    assert inbox.json()==[]

@pytest.mark.parametrize("state",["REVOKED","EXPIRED"])
def test_invalid_sessions_are_rejected_directly_and_via_gateway(state):
    token=os.environ["T23_"+state+"_TOKEN"]
    routes=[os.environ["T23_AUTH_URL"]+"/internal/auth/validate",
      os.environ["T23_GAME_URL"]+"/api/player/stats",os.environ["T23_PROGRESS_URL"]+"/api/progression",
      os.environ["T23_NOTIFICATION_URL"]+"/api/notifications"]
    routes += [os.environ["T23_GATEWAY_URL"]+path for path in ["/api/player/stats","/api/progression","/api/notifications","/api/notifications/preferences","/api/player/rewards"]]
    for route in routes:
        response=httpx.get(route,headers={"Authorization":"Bearer "+token},timeout=15)
        assert response.status_code==401

def test_daily_penalty_and_recovery_remain_once_in_storage(databases):
    owner=os.environ["T23_RECOVERY_USER"]
    player=rows(databases,"game","SELECT hp,last_recovery_date FROM game_players WHERE user_id=%s",(owner,))[0]
    assert player["hp"]==100
    assert player["last_recovery_date"] is not None
    assert len(rows(databases,"game","SELECT scheduled_date FROM game_missed_days WHERE user_id=%s",(owner,)))==1
    assert len(rows(databases,"progress","SELECT event_id FROM progress_outbox WHERE event_type='progress.missed' AND data->>'userId'=%s",(owner,)))==1
