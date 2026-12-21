import unittest
import os
import json
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path
from uuid import uuid4
from datetime import date, datetime, timedelta, timezone
from dataclasses import replace
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from concurrent.futures import ThreadPoolExecutor
import httpx
import pika
import psycopg2
from psycopg2.extras import Json
from progress.core.model import Session, DaySnapshot, Failure, ZONE, instant, monday, canonical, stable
from progress.core.rules import compliance, stagnation
from progress.core.service import ProgressService
from progress.adapters.database import Database, PgRepository, migrate
from progress.adapters.config import Settings
from progress.adapters.remote import Remote
from progress.adapters.messaging import Broker, Outbox, Consumer, QUEUE, FAILED
from progress.adapters.codec import decode
from progress.adapters.legacy import import_legacy
from tests.helpers import USER, payload, session, envelope, event

ENV = os.environ
TODAY = datetime.now(ZONE).date()
TARGET = Path("target")

def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1",0))
        return s.getsockname()[1]

def wait(check, seconds=60):
    until=time.monotonic()+seconds
    last=None
    while time.monotonic()<until:
        try:
            if check():return
        except Exception as e:last=e
        time.sleep(.2)
    raise AssertionError(f"Condition not completed: {type(last).__name__ if last else 'false'}")

@unittest.skipUnless(ENV.get("PROGRESS_TEST_DB_URL"), "Use scripts/verify.ps1 for isolated integration")
class Integration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not ENV["PROGRESS_TEST_DB_URL"].split("?")[0].endswith("/progress15_test"):
            raise RuntimeError("Refusing non-test database")
        TARGET.mkdir(exist_ok=True)
        cls.processes=[];cls.logs=[];cls.snapshots={};cls.days={};cls.ai_suggestions=None
        cls.secret=ENV["PROGRESS_TEST_TOKEN"]
        class Peers(BaseHTTPRequestHandler):
            def do_GET(self):
                if self.headers.get("X-Service-Token")!=cls.secret:
                    self.send_response(403);self.end_headers();return
                if self.path.startswith("/internal/ai/suggestions/"):
                    value=cls.ai_suggestions
                elif "/days/" in self.path:
                    value=cls.days.get(self.path)
                else:value=cls.snapshots.get(self.path)
                raw=canonical(value if value is not None else {"message":"not available"}).encode()
                self.send_response(200 if value is not None else 503);self.send_header("Content-Type","application/json");self.end_headers();self.wfile.write(raw)
            def log_message(self,*args):pass
        cls.peers=ThreadingHTTPServer(("127.0.0.1",0),Peers)
        threading.Thread(target=cls.peers.serve_forever,daemon=True).start()
        cls.peer_url=f"http://127.0.0.1:{cls.peers.server_address[1]}"
        cls.auth_port,cls.progress_port,cls.game_port,cls.gateway_port=[free_port() for _ in range(4)]
        cls.auth_url=f"http://127.0.0.1:{cls.auth_port}";cls.url=f"http://127.0.0.1:{cls.progress_port}"
        cls.game_url=f"http://127.0.0.1:{cls.game_port}";cls.edge=f"http://127.0.0.1:{cls.gateway_port}"
        cls.http=httpx.Client(timeout=15)
        cls.addClassCleanup(cls.cleanup)
        cls.java(ENV["PROGRESS_TEST_AUTH_JAR"],"auth.log",[
            f"--server.port={cls.auth_port}",*cls.datasource(ENV["PROGRESS_TEST_AUTH_DB_URL"]),
            "--auth.broker.host=127.0.0.1",f"--auth.broker.port={ENV['PROGRESS_TEST_RABBIT_PORT']}",
            "--auth.broker.username=progress15",f"--auth.broker.password={ENV['PROGRESS_TEST_PASSWORD']}"])
        wait(lambda:cls.http.get(cls.auth_url+"/health").status_code==200)
        config=dict(ENV,PROGRESS_DATABASE_URL=ENV["PROGRESS_TEST_DB_URL"],PROGRESS_RUN_MIGRATIONS="true",
                    PROGRESS_INTERNAL_TOKEN=cls.secret,AUTH_URL=cls.auth_url,TRAINING_URL=cls.peer_url,AI_URL=cls.peer_url,
                    RABBITMQ_HOST="127.0.0.1",RABBITMQ_PORT=ENV["PROGRESS_TEST_RABBIT_PORT"],RABBITMQ_USER="progress15",
                    RABBITMQ_PASSWORD=ENV["PROGRESS_TEST_PASSWORD"],RABBITMQ_VHOST="levelandlift",PROGRESS_DAILY_ENABLED="false")
        cls.spawn([sys.executable,"-m","uvicorn","progress.app:create_app","--factory","--host","127.0.0.1","--port",str(cls.progress_port)],"progress.log",config)
        wait(lambda:cls.http.get(cls.url+"/health").status_code==200)
        cls.java(ENV["PROGRESS_TEST_GAME_JAR"],"game.log",[
            f"--server.port={cls.game_port}",*cls.datasource(ENV["PROGRESS_TEST_GAME_DB_URL"]),
            f"--game.auth-url={cls.auth_url}",f"--game.progress-url={cls.url}",f"--game.training-url={cls.peer_url}",
            f"--game.internal-token={cls.secret}","--game.reconcile-enabled=false","--game.broker.host=127.0.0.1",
            f"--game.broker.port={ENV['PROGRESS_TEST_RABBIT_PORT']}","--game.broker.user=progress15",f"--game.broker.password={ENV['PROGRESS_TEST_PASSWORD']}"])
        wait(lambda:cls.http.get(cls.game_url+"/health").status_code==200)
        cls.java(ENV["PROGRESS_TEST_GATEWAY_JAR"],"gateway.log",[
            f"--server.port={cls.gateway_port}","--gateway.mode=services",f"--gateway.auth={cls.auth_url}",
            f"--gateway.progress={cls.url}",f"--gateway.gamification={cls.game_url}","--gateway.validation-timeout=3s"])
        wait(lambda:cls.http.get(cls.edge+"/health").status_code==200)
        cls.db=Database(ENV["PROGRESS_TEST_DB_URL"]);cls.db.open()
        cls.settings=replace(Settings.load(),auth_url=cls.auth_url,training_url=cls.peer_url,ai_url=cls.peer_url,secret=cls.secret)
        cls.remote=Remote(cls.settings)
        cls.service=ProgressService(cls.db.uow,cls.remote,lambda:datetime.now(timezone.utc))
        cls.broker=Broker(cls.settings)
        wait(lambda:cls.queue_exists(QUEUE))

    @classmethod
    def datasource(cls,url):
        # Java accepts JDBC URLs; Python URLs carry ephemeral test credentials only.
        jdbc="jdbc:postgresql://"+url.split("@",1)[1]
        return ["--spring.datasource.url="+jdbc,"--spring.datasource.username=progress15",
                "--spring.datasource.password="+ENV["PROGRESS_TEST_PASSWORD"],"--spring.flyway.user=progress15",
                "--spring.flyway.password="+ENV["PROGRESS_TEST_PASSWORD"],"--spring.datasource.hikari.connection-timeout=1000"]
    @classmethod
    def spawn(cls,command,log,environment=None):
        handle=(TARGET/log).open("w",encoding="utf-8");cls.logs.append(handle)
        process=subprocess.Popen(command,env=environment,stdout=handle,stderr=subprocess.STDOUT)
        cls.processes.append(process);return process
    @classmethod
    def java(cls,jar,log,args):return cls.spawn([ENV["PROGRESS_TEST_JAVA"],"-jar",jar,*args],log)
    @classmethod
    def cleanup(cls):
        for p in reversed(cls.processes):
            p.terminate()
            try:p.wait(timeout=15)
            except subprocess.TimeoutExpired:p.kill();p.wait(timeout=5)
        for f in cls.logs:f.close()
        if hasattr(cls,"db"):cls.db.close()
        if hasattr(cls,"remote"):cls.remote.close()
        if hasattr(cls,"http"):cls.http.close()
        if hasattr(cls,"peers"):cls.peers.shutdown();cls.peers.server_close()
    @classmethod
    def queue_exists(cls,q):
        try:
            with cls.broker.connection() as c:c.channel().queue_declare(q,passive=True);return True
        except Exception:return False
    def sql(self,query,args=()):
        with self.db.connection() as c,c.cursor() as cur:
            cur.execute(query,args)
            return cur.fetchall() if cur.description else None
    def count(self,table,where="TRUE",args=()):return self.sql(f"SELECT COUNT(*) AS n FROM {table} WHERE {where}",args)[0]["n"]
    def register(self):
        r=self.http.post(self.edge+"/api/auth/register",json={"username":"test_"+uuid4().hex[:24],"password":"test-password123"})
        self.assertEqual(201,r.status_code,r.text);a=r.json();headers={"Authorization":"Bearer "+a["token"]}
        wait(lambda:self.http.get(self.game_url+"/api/player/stats",headers=headers).status_code==200)
        return a,headers
    def publish(self,root):self.broker.publish(root)
    def consume(self,root):self.service.consume(decode(canonical(root).encode()))
    def day_snapshot(self,user,d,sessions,finalized=True):
        self.days[f"/internal/training/users/{user}/days/{d.isoformat()}"]={"userId":user,"date":d.isoformat(),"finalized":finalized,"sessions":[s.wire() if isinstance(s,Session) else s for s in sessions]}
    def body(self,user,p):return Session.parse(p,user)
    def stop_container(self,action,key):
        name=ENV[key]
        self.assertTrue(name.startswith("level-progress15-"));subprocess.run(["docker",action,name],check=True,stdout=subprocess.DEVNULL,timeout=60)
    def test_01_gateway_identity_revocation_and_ai_fallback(self):
        a,h=self.register();b,_=self.register()
        r=self.http.get(self.edge+"/api/progression",headers={**h,"X-User-Id":b["id"]},params={"userId":b["id"]})
        self.assertEqual(200,r.status_code,r.text);data=r.json();self.assertEqual(a["id"],data["userId"]);self.assertEqual("America/Guayaquil",data["timeZone"]);self.assertFalse(data["aiAvailable"]);self.assertEqual([],data["suggestions"])
        self.assertEqual(401,self.http.get(self.url+"/api/progression").status_code)
        self.assertEqual(403,self.http.get(self.url+"/internal/progress/metrics/"+a["id"]).status_code)
        self.assertEqual(404,self.http.get(self.edge+"/internal/progress/metrics/"+a["id"],headers=h).status_code)
        self.assertEqual(204,self.http.post(self.edge+"/api/auth/logout",headers=h).status_code)
        self.assertEqual(401,self.http.get(self.url+"/api/progression",headers=h).status_code)
    def test_02_repeated_events_and_concurrent_business_retries(self):
        a,_=self.register();p=payload(TODAY);e=envelope("training.scheduled",a["id"],p,at=datetime.now(timezone.utc).isoformat())
        self.publish(e);self.publish(e);wait(lambda:self.count("progress_inbox","event_id=%s",(e["eventId"],))==1)
        with ThreadPoolExecutor(max_workers=6) as pool:
            list(pool.map(self.consume,[{**e,"eventId":str(uuid4())} for _ in range(12)]))
        self.assertEqual(1,self.count("progress_sessions","user_id=%s",(a["id"],)))
        self.assertEqual(1,self.sql("SELECT revision FROM progress_users WHERE user_id=%s",(a["id"],))[0]["revision"])
    def test_03_full_completion_and_daily_miss_reach_real_gamification_once(self):
        a,h=self.register();user=a["id"];done_day=TODAY-timedelta(days=2);missed_day=TODAY-timedelta(days=1)
        p=payload(done_day);self.publish(envelope("training.scheduled",user,p))
        wait(lambda:self.count("progress_sessions","quest_id=%s",(p["questId"],))==1)
        r=self.http.put(self.game_url+"/internal/gamification/reservations/"+p["questId"],headers={"X-Service-Token":self.secret},json={"userId":user});self.assertEqual(200,r.status_code,r.text)
        done=payload(done_day,"COMPLETED",revision=2,quest=p["questId"]);done["baseXp"]=1000
        self.publish(envelope("training.completed",user,done,at=done["completedAt"]))
        wait(lambda:self.service.metrics(user)["compliance"]["currentDays"]==1)
        wait(lambda:self.http.get(self.game_url+"/api/player/stats",headers=h).json().get("level")==2)
        pending=[payload(missed_day),payload(missed_day)]
        for item in pending:self.consume(envelope("training.scheduled",user,item))
        self.day_snapshot(user,done_day,[self.body(user,done)]);self.day_snapshot(user,missed_day,[self.body(user,x) for x in pending])
        self.service.review(user);self.service.review(user)
        wait(lambda:self.http.get(self.game_url+"/api/player/stats",headers=h).json().get("hp")==85)
        self.assertEqual(1,self.count("progress_outbox","event_type='progress.missed' AND data->>'userId'=%s",(user,)))
        for item in pending:self.consume(envelope("training.scheduled",user,item))
        self.assertEqual(85,self.http.get(self.game_url+"/api/player/stats",headers=h).json()["hp"])
    def test_04_revision_gap_reconciles_and_stale_delivery_cannot_regress(self):
        a,_=self.register();user=a["id"];p=payload(TODAY);self.consume(envelope("training.scheduled",user,p))
        canonical_session=self.body(user,{**p,"revision":5,"status":"CANCELLED"})
        self.snapshots[f"/internal/training/quests/{p['questId']}/projection"]=canonical_session.wire()
        self.consume(envelope("training.rescheduled",user,{**p,"revision":3}))
        self.consume(envelope("training.scheduled",user,p))
        self.assertEqual((5,"CANCELLED"),tuple(self.sql("SELECT revision,status FROM progress_sessions WHERE quest_id=%s",(p["questId"],))[0].values()))
        with self.assertRaises(Failure):self.consume(envelope("training.scheduled",user,{**p,"revision":5,"title":"changed"}))
    def test_05_confirmed_bodyweight_plateau_publishes_one_stable_alert(self):
        a,_=self.register();user=a["id"];week=monday(TODAY);history=[]
        for i in (3,2,1):
            d=week-timedelta(weeks=i);p=payload(d,"COMPLETED",weight=0,name="Push Up");history.append(self.body(user,p));self.consume(envelope("training.completed",user,p))
        for i in range(1,22):
            d=week-timedelta(days=i);self.day_snapshot(user,d,[s for s in history if s.scheduled_date==d])
        self.assertEqual(0,self.count("progress_outbox","event_type='progress.stagnated' AND data->>'userId'=%s",(user,)))
        with self.broker.connection() as c:
            ch=c.channel();q="notification-contract-"+uuid4().hex;ch.queue_declare(q,durable=True);ch.queue_bind(q,self.broker.settings.broker_exchange,"progress.stagnated")
        self.service.review(user);self.service.review(user)
        self.assertEqual(1,self.count("progress_outbox","event_type='progress.stagnated' AND data->>'userId'=%s",(user,)))
        wait(lambda:self.count("progress_outbox","event_type='progress.stagnated' AND data->>'userId'=%s AND published_at IS NULL",(user,))==0)
        with self.broker.connection() as c:
            ch=c.channel();m,props,body=ch.basic_get(q,auto_ack=False);self.assertIsNotNone(m);data=json.loads(body);eid=data["eventId"];self.assertEqual(2,props.delivery_mode);self.assertEqual("REPETITIONS",data["data"]["metric"]);self.assertEqual([30,30,30],[w["value"] for w in data["data"]["weeks"]]);self.assertEqual(stable(f"progress.stagnated:{user}:push up:{week}"),eid)
        with self.broker.connection() as c:
            ch=c.channel();m,props,body=ch.basic_get(q,auto_ack=False);self.assertTrue(m.redelivered);self.assertEqual(eid,json.loads(body)["eventId"]);ch.basic_ack(m.delivery_tag)
    def test_06_invalid_message_is_isolated_and_next_valid_message_advances(self):
        a,_=self.register();user=a["id"];p=payload(TODAY);bad=envelope("training.scheduled",user,p);bad["version"]=2
        self.publish(bad);valid=envelope("training.scheduled",user,p);self.publish(valid)
        wait(lambda:self.count("progress_inbox","event_id=%s",(valid["eventId"],))==1)
        with self.broker.connection() as c:
            ch=c.channel();wait(lambda:ch.queue_declare(FAILED,passive=True).method.message_count>=1)
            m,props,body=ch.basic_get(FAILED,auto_ack=True);self.assertEqual(bad["eventId"],props.message_id)
        self.assertEqual(0,self.count("progress_inbox","event_id=%s",(bad["eventId"],)))
    def test_07_unavailable_snapshot_exhausts_three_durable_retries(self):
        a,_=self.register();p=payload(TODAY,revision=8);e=envelope("training.scheduled",a["id"],p);self.publish(e)
        with self.broker.connection() as c:
            ch=c.channel();wait(lambda:ch.queue_declare(FAILED,passive=True).method.message_count>=1,45)
            m,props,body=ch.basic_get(FAILED,auto_ack=True);self.assertEqual(e["eventId"],props.message_id);self.assertEqual(4,props.headers["progress-retry-count"])
        self.assertEqual(0,self.count("progress_inbox","event_id=%s",(e["eventId"],)))
    def test_08_broker_outage_retains_committed_projection_and_outbox(self):
        a,_=self.register();user=a["id"];self.service.metrics(user)
        wait(lambda:self.count("progress_outbox","data->>'userId'=%s AND published_at IS NULL",(user,))==0)
        self.stop_container("stop","PROGRESS_TEST_RABBIT_CONTAINER")
        try:
            self.consume(envelope("training.scheduled",user,payload(TODAY)))
            self.assertEqual(1,self.count("progress_sessions","user_id=%s",(user,)))
            self.assertGreater(self.count("progress_outbox","data->>'userId'=%s AND published_at IS NULL",(user,)),0)
        finally:self.stop_container("start","PROGRESS_TEST_RABBIT_CONTAINER")
        wait(lambda:self.queue_exists(QUEUE))
        self.sql("UPDATE progress_outbox SET next_attempt_at=CURRENT_TIMESTAMP WHERE published_at IS NULL")
        wait(lambda:self.count("progress_outbox","data->>'userId'=%s AND published_at IS NULL",(user,))==0)
    def test_09_outbox_failure_rolls_back_projection_and_inbox(self):
        a,_=self.register();user=a["id"];e=envelope("training.scheduled",user,payload(TODAY))
        self.sql("ALTER TABLE progress_outbox ADD CONSTRAINT deny_test_event CHECK (data->>'userId' <> '"+user+"')")
        try:
            with self.assertRaises(psycopg2.Error):self.consume(e)
            self.assertEqual(0,self.count("progress_sessions","user_id=%s",(user,)))
            self.assertEqual(0,self.count("progress_inbox","event_id=%s",(e["eventId"],)))
        finally:self.sql("ALTER TABLE progress_outbox DROP CONSTRAINT deny_test_event")
        self.consume(e);self.assertEqual(1,self.count("progress_sessions","user_id=%s",(user,)))
    def test_10_java_reference_results_match_python_port(self):
        reference=json.loads(Path(ENV["PROGRESS_TEST_REFERENCE_RESULTS"]).read_text(encoding="utf-8"))
        today=date(2026,11,3);values=[session(today-timedelta(weeks=2)),session(today-timedelta(weeks=1)),session(today-timedelta(days=6),"PAUSED"),session(today),session(today,"PENDING")]
        self.assertEqual(reference["initial"],compliance(values,today).wire());values[-1]=session(today);self.assertEqual(reference["completed"],compliance(values,today).wire());values.append(replace(session(today-timedelta(days=1)),completed_at=instant("2026-11-03T16:00:00Z")));self.assertEqual(reference["late"],compliance(values,today).wire())
        history=[session(date(2026,10,26)-timedelta(weeks=i)) for i in (1,2,3)]
        self.assertEqual(reference["stagnated"],[x["exercise"] for x in stagnation(history,date(2026,11,1))])
    def test_11_migration_preserves_ids_pauses_marks_and_rolls_back_invalid_source(self):
        owner=str(uuid4()).upper();quest=str(uuid4());schema="legacy_"+uuid4().hex;past=TODAY-timedelta(days=3)
        self.sql(f"CREATE SCHEMA {schema}")
        self.sql(f"CREATE TABLE {schema}.players(id VARCHAR PRIMARY KEY,streak_days INT)")
        self.sql(f"CREATE TABLE {schema}.routine_quests(id VARCHAR PRIMARY KEY,owner_id VARCHAR,name VARCHAR,status VARCHAR,scheduled_date DATE,original_scheduled_date DATE,completed_at TIMESTAMPTZ,inactivity_reviewed BOOLEAN)")
        self.sql(f"CREATE TABLE {schema}.quest_exercises(quest_id VARCHAR,exercise_order INT,exercise_name VARCHAR,target_sets INT,completed_sets INT,completed_reps INT,completed_weight_kg DOUBLE PRECISION)")
        self.sql(f"CREATE TABLE {schema}.training_pauses(id VARCHAR PRIMARY KEY,owner_id VARCHAR,start_date DATE,end_date DATE,reason VARCHAR)")
        self.sql(f"INSERT INTO {schema}.players VALUES(%s,4)",(owner,));self.sql(f"INSERT INTO {schema}.routine_quests VALUES(%s,%s,'Legacy','COMPLETED',%s,%s,%s,TRUE)",(quest,owner,past,past,datetime.combine(past,datetime.min.time(),tzinfo=ZONE)+timedelta(hours=12)))
        self.sql(f"INSERT INTO {schema}.quest_exercises VALUES(%s,0,'Push Up',3,3,10,0)",(quest,));self.sql(f"INSERT INTO {schema}.training_pauses VALUES(%s,%s,%s,NULL,'HEALTH')",(str(uuid4()),owner,TODAY))
        source=ENV["PROGRESS_TEST_DB_URL"]+f"&options=-csearch_path%3D{schema}"
        self.assertEqual(1,import_legacy(self.db,source)["sessions"]);self.assertEqual(1,import_legacy(self.db,source)["reviewedDays"])
        self.assertEqual(owner,self.sql("SELECT user_id FROM progress_users WHERE user_id=%s",(owner,))[0]["user_id"])
        self.assertEqual(4,self.sql("SELECT best_days FROM progress_users WHERE user_id=%s",(owner,))[0]["best_days"])
        self.service.review(owner);self.assertEqual(0,self.count("progress_outbox","event_type='progress.missed' AND data->>'userId'=%s",(owner,)))
        staged=str(uuid4());self.sql(f"INSERT INTO {schema}.players VALUES(%s,0)",(staged,));self.sql(f"INSERT INTO {schema}.routine_quests VALUES('zz-invalid',%s,'Bad','PENDING',NULL,NULL,NULL,FALSE)",(staged,))
        with self.assertRaises(Failure):import_legacy(self.db,source)
        self.assertEqual(0,self.count("progress_users","user_id=%s",(staged,)))
        upgrade="upgrade_"+uuid4().hex;self.sql(f"CREATE SCHEMA {upgrade}");url=ENV["PROGRESS_TEST_DB_URL"]+f"&options=-csearch_path%3D{upgrade}"
        migrate(url,target=1)
        with psycopg2.connect(url) as c,c.cursor() as cur:cur.execute("INSERT INTO progress_users(user_id,best_days) VALUES(%s,9)",(owner,))
        migrate(url)
        self.assertEqual(9,self.sql(f"SELECT best_days FROM {upgrade}.progress_users")[0]["best_days"])
    def test_12_internal_metrics_avoid_ai_recursion_and_cached_suggestions_survive_outage(self):
        a,h=self.register();user=a["id"];suggestion={"id":str(uuid4()),"ownerId":user,"title":"Prueba","recommendation":"Sugerencia de prueba","createdAt":datetime.now(timezone.utc).isoformat()}
        type(self).ai_suggestions=[suggestion]
        try:
            r=self.http.get(self.edge+"/api/progression",headers=h);self.assertTrue(r.json()["aiAvailable"]);self.assertEqual([suggestion],r.json()["suggestions"])
        finally:type(self).ai_suggestions=None
        r=self.http.get(self.edge+"/api/progression",headers=h);self.assertFalse(r.json()["aiAvailable"]);self.assertEqual([suggestion],r.json()["suggestions"])
        internal=self.http.get(self.url+"/internal/progress/metrics/"+user,headers={"X-Service-Token":self.secret});self.assertEqual(200,internal.status_code);self.assertNotIn("suggestions",internal.json())
        snap=self.http.get(self.url+"/internal/progress/compliance/"+user,headers={"X-Service-Token":self.secret});self.assertEqual({"userId","revision","compliance"},set(snap.json()))
    def test_13_database_outage_fails_closed_and_recovers(self):
        self.stop_container("stop","PROGRESS_TEST_PG_CONTAINER")
        try:self.assertEqual(503,self.http.get(self.url+"/health").status_code)
        finally:self.stop_container("start","PROGRESS_TEST_PG_CONTAINER")
        wait(lambda:self.http.get(self.url+"/health").status_code==200)
        wait(lambda:self.http.get(self.auth_url+"/health").status_code==200)
        wait(lambda:self.http.get(self.game_url+"/health").status_code==200)
        # Recover every service and reset the separate direct-test pool after the shared outage.
        self.db.close();self.db.open()

    def test_14_analytics_known_range_matches_history_and_chart_and_is_owned(self):
        a,h=self.register();b,bh=self.register();user=a["id"]
        start=date(2026,1,1);end=date(2026,1,31)
        for d,weight in ((date(2026,1,5),10),(date(2026,1,12),20)):
            root=envelope("training.completed",user,payload(d,"COMPLETED",weight=weight,name="Press"))
            self.consume(root);self.consume(root)
            self.consume({**root,"eventId":str(uuid4())})
        self.consume(envelope("training.completed",b["id"],payload(date(2026,1,5),"COMPLETED",weight=500,name="Press")))
        before=self.count("progress_outbox","data->>'userId'=%s",(user,))
        params={"start":start.isoformat(),"end":end.isoformat(),"exercise":"press","limit":1,"userId":b["id"]}
        r=self.http.get(self.edge+"/api/progression/analytics",params=params,headers={**h,"X-User-Id":b["id"]})
        self.assertEqual(200,r.status_code,r.text);result=r.json()
        self.assertEqual(900,result["summary"]["volumeKgReps"]);self.assertEqual(20,result["summary"]["maxWeightKg"])
        self.assertEqual(900,sum(p["volumeKgReps"] or 0 for p in result["series"]))
        self.assertEqual(2,result["history"]["total"]);self.assertEqual(1,len(result["history"]["items"]))
        self.assertEqual(100,result["summary"]["compliance"]["percentage"])
        self.assertIn("no-store",r.headers["cache-control"])
        self.assertEqual(before,self.count("progress_outbox","data->>'userId'=%s",(user,)))
        params["offset"]=1
        page=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).json()
        self.assertEqual(result["summary"],page["summary"]);self.assertEqual(result["series"],page["series"])
        foreign=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=bh).json()
        self.assertEqual(15000,foreign["summary"]["volumeKgReps"])
        self.assertEqual(401,self.http.get(self.url+"/api/progression/analytics",params=params).status_code)
        self.assertEqual(204,self.http.post(self.edge+"/api/auth/logout",headers=h).status_code)
        self.assertEqual(401,self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).status_code)

    def test_15_analytics_no_data_zero_load_and_business_midnight(self):
        a,h=self.register();user=a["id"]
        params={"start":"2026-01-01","end":"2026-01-31","groupBy":"month"}
        empty=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).json()
        self.assertFalse(empty["hasRecords"]);self.assertIsNone(empty["summary"]["volumeKgReps"])
        p=payload(date(2026,1,31),"COMPLETED",weight=0,reps=12,name="Flexión");p["completedAt"]="2026-02-01T04:59:59Z"
        self.consume(envelope("training.completed",user,p))
        zero=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).json()
        self.assertTrue(zero["hasRecords"]);self.assertEqual(36,zero["summary"]["bodyweightRepetitions"])
        self.assertIsNone(zero["summary"]["maxWeightKg"]);self.assertEqual("2026-01-31",zero["history"]["items"][0]["completedOn"])
        self.assertEqual(date(2026,1,31),self.sql("SELECT completed_date FROM progress_sessions WHERE quest_id=%s",(p["questId"],))[0]["completed_date"])
        params.update(start="2026-02-01",end="2026-02-28")
        following=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).json()
        self.assertFalse(following["hasRecords"]);self.assertEqual("2026-01-01",following["comparison"]["start"])
        for invalid in ({"start":"bad"},{"end":"2025-01-01"},{"groupBy":"day"},{"limit":0},{"exercise":""}):
            r=self.http.get(self.edge+"/api/progression/analytics",params={**params,**invalid},headers=h)
            self.assertEqual(400,r.status_code,r.text)

    def test_16_analytics_known_and_unknown_exercise_membership(self):
        a,h=self.register();user=a["id"];catalog=str(uuid4())
        done=payload(date(2026,1,5),"COMPLETED",name="Press");done["exercises"][0]["catalogId"]=catalog
        self.consume(envelope("training.completed",user,done))
        pending=payload(date(2026,1,6));pending["exercises"]=[{"name":"Press","catalogId":catalog,"sets":0,"reps":0,"weightKg":0,"targetSets":3}]
        self.consume(envelope("training.scheduled",user,pending))
        params={"start":"2026-01-01","end":"2026-01-31","catalogId":catalog}
        result=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).json()
        self.assertEqual(50,result["summary"]["compliance"]["percentage"])
        self.assertEqual(1,result["summary"]["recordCount"])
        self.consume(envelope("training.scheduled",user,payload(date(2026,1,7))))
        incomplete=self.http.get(self.edge+"/api/progression/analytics",params=params,headers=h).json()
        self.assertIsNone(incomplete["summary"]["compliance"]["percentage"])
        self.assertFalse(incomplete["summary"]["compliance"]["coverageComplete"])
        self.assertTrue(incomplete["hasRecords"])

    def test_17_analytics_migration_backfills_local_date_and_preserves_snapshot(self):
        owner=str(uuid4());schema="analytics20_"+uuid4().hex
        self.sql(f"CREATE SCHEMA {schema}")
        url=ENV["PROGRESS_TEST_DB_URL"]+f"&options=-csearch_path%3D{schema}"
        migrate(url,target=1)
        p=payload(date(2026,1,31),"COMPLETED");p["completedAt"]="2026-02-01T04:59:59Z"
        snapshot=Session.parse(p,owner).wire()
        with psycopg2.connect(url) as c,c.cursor() as cur:
            cur.execute("INSERT INTO progress_users(user_id) VALUES(%s)",(owner,))
            cur.execute("INSERT INTO progress_sessions(quest_id,user_id,revision,scheduled_date,status,snapshot) VALUES(%s,%s,1,%s,'COMPLETED',%s)",
                        (p["questId"],owner,date(2026,1,31),Json(snapshot)))
        migrate(url);migrate(url)
        row=self.sql(f"SELECT completed_date,snapshot FROM {schema}.progress_sessions")[0]
        self.assertEqual(date(2026,1,31),row["completed_date"])
        self.assertEqual(snapshot,row["snapshot"])


if __name__=="__main__":unittest.main(verbosity=2)
