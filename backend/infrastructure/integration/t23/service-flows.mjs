import {it,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {once} from 'node:events';
import {writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createRequire} from 'node:module';
const require=createRequire(new URL('../../../services/notification-service/package.json',import.meta.url));
const {Pool}=require('pg');

export function register(context){
  let actors,recoveryActor,revokedActor,expiredActor;
  const pools=new Map(),result={runId:process.env.T23_RUN_ID,cases:{}};
  function pool(kind){
    const c=context(),expected={AUTH:'auth16_test',GAME:'game16_test',PROGRESS:'progress16_test'}[kind];
    const uri=c.env['NOTIF_TEST_'+kind+'_DB_URL'];
    assert.equal(new URL(uri).pathname,'/'+expected,'Refusing a non-test database');
    if(!pools.has(kind)){const p=new Pool({connectionString:uri,connectionTimeoutMillis:3000});p.on('error',()=>{});pools.set(kind,p);}
    return pools.get(kind);
  }
  const sql=async(kind,query,args=[]) => (await pool(kind).query(query,args)).rows;
  const n=async(kind,query,args=[])=>Number((await sql(kind,query,args))[0].n);
  async function evidence(name,value){result.cases[name]=value;await writeFile(resolve(process.env.T23_REPORT_DIR,'services.json'),JSON.stringify(result,null,2));}
  after(async()=>{await Promise.all([...pools.values()].map(p=>p.end()));});
  async function fresh(){const c=context(),a=await c.register();await c.data(await c.http(c.edge+'/api/notifications/preferences','PUT',a.token,
    {missionAlerts:true,recordAlerts:true,levelAlerts:true,stagnationAlerts:true,remindersEnabled:false,reminderTime:'08:00',timeZone:'America/Guayaquil'}));return a;}
  async function seen(kind,id){
    const c=context();return kind==='NOTIFICATION'?c.count('notification_inbox','event_id=$1',[id]):n(kind,'SELECT COUNT(*) AS n FROM '+(kind==='GAME'?'game':'progress')+'_inbox WHERE event_id=$1',[id]);
  }
  async function allSeen(id){await context().wait(async()=>(await Promise.all(['GAME','PROGRESS','NOTIFICATION'].map(k=>seen(k,id)))).every(n=>n===1));}
  async function scheduled(a,day){
    const c=context(),body=c.p({scheduledDate:day}),event=c.root('training.scheduled',a.id,body);
    c.snapshots.set(body.questId,{userId:a.id,...body});await c.publish(event);
    await c.wait(async()=>await seen('PROGRESS',event.eventId)===1&&await seen('NOTIFICATION',event.eventId)===1);
    return {body,event};
  }
  async function reserve(a,q){const c=context();assert.equal((await c.http(c.gameUrl+'/internal/gamification/reservations/'+q,'PUT',null,{userId:a.id},{'X-Service-Token':c.config.secret})).status,200);}
  async function closed(a,q,weight,xp=1000){
    const c=context(),body=c.completed(c.today,q,weight,xp);c.snapshots.set(q,{userId:a.id,...body});
    return c.root('training.completed',a.id,body);
  }

  it('#23 misión persistida: recompensa, récord, racha y avisos coinciden con HTTP y otra cuenta queda aislada',async()=>{
    const c=context(),a=await fresh(),b=await fresh(),quests=[];
    assert.equal(await n('AUTH','SELECT COUNT(*) AS n FROM auth_outbox WHERE user_id=$1',[a.id]),1);
    for(const weight of [20,30]){
      const {body}=await scheduled(a,c.today);quests.push(body.questId);await reserve(a,body.questId);
      const e=await closed(a,body.questId,weight);await c.publish(e);await c.publish(e);await allSeen(e.eventId);
      const redelivery={...e,eventId:randomUUID()};await c.publish(redelivery);await allSeen(redelivery.eventId);
    }
    await c.wait(async()=>await c.count('notification_messages','owner_id=$1',[a.id])===4);
    const progress=await c.data(await c.http(c.edge+'/api/progression','GET',a.token));
    assert.equal(progress.compliance.currentDays,1);assert.equal(progress.compliance.completedDaysThisWeek,1);
    assert.equal(progress.compliance.plannedDaysThisWeek,1);
    await c.wait(async()=>JSON.parse((await sql('GAME','SELECT compliance_json FROM game_players WHERE user_id=$1',[a.id]))[0].compliance_json).currentDays===1);
    const player=(await sql('GAME','SELECT level,xp,hp,total_personal_records AS records FROM game_players WHERE user_id=$1',[a.id]))[0];
    assert.deepEqual(player,{level:2,xp:1500,hp:100,records:1});
    const stats=await c.data(await c.http(c.edge+'/api/player/stats?userId='+b.id,'GET',a.token));
    assert.equal(stats.userId,a.id);for(const k of ['level','xp','hp'])assert.equal(stats[k],player[k]);
    const rewards=(await sql('GAME','SELECT awarded_xp FROM game_rewards WHERE user_id=$1 ORDER BY awarded_xp',[a.id])).map(r=>r.awarded_xp);
    assert.deepEqual(rewards,[1000,1500]);
    assert.equal(await n('GAME',"SELECT COUNT(*) AS n FROM game_reservations WHERE user_id=$1 AND status='SETTLED'",[a.id]),2);
    assert.equal((await c.data(await c.http(c.edge+'/api/player/rewards','GET',a.token))).pendingCount,0);
    assert.equal(await n('PROGRESS',"SELECT COUNT(*) AS n FROM progress_sessions WHERE user_id=$1 AND status='COMPLETED'",[a.id]),2);
    const persisted=(await sql('PROGRESS','SELECT summary FROM progress_users WHERE user_id=$1',[a.id]))[0].summary;
    assert.deepEqual(persisted,progress.compliance);
    const analytics=await c.data(await c.http(c.edge+'/api/progression/analytics?start='+c.today+'&end='+c.today,'GET',a.token));
    assert.equal(analytics.summary.volumeKgReps,1500);assert.equal(analytics.history.total,2);
    assert.equal(analytics.series.reduce((n,p)=>n+(p.volumeKgReps??0),0),1500);
    const alerts=Object.fromEntries((await c.sql('SELECT type,COUNT(*)::int AS n FROM notification_messages WHERE owner_id=$1 GROUP BY type',[a.id])).map(r=>[r.type,r.n]));
    assert.deepEqual(alerts,{MISSION:2,LEVEL:1,RECORD:1});
    // Inspect real producer outboxes and their consumer inboxes, not fabricated alert events.
    const produced=await sql('GAME',"SELECT event_id,event_type,data_json FROM game_outbox WHERE data_json::jsonb->>'userId'=$1",[a.id]);
    for(const row of produced){assert.equal(JSON.parse(row.data_json).userId,a.id);assert.equal(await seen('NOTIFICATION',row.event_id),1);}
    const projection=await sql('PROGRESS',"SELECT event_id,data FROM progress_outbox WHERE event_type='progress.compliance' AND data->>'userId'=$1 ORDER BY occurred_at",[a.id]);
    for(const row of projection){await c.wait(async()=>await seen('GAME',row.event_id)===1);assert.equal(row.data.userId,a.id);}
    const otherStats=await c.data(await c.http(c.edge+'/api/player/stats?userId='+a.id,'GET',b.token));
    const otherHistory=await c.data(await c.http(c.edge+'/api/progression/analytics?start='+c.today+'&end='+c.today+'&userId='+a.id,'GET',b.token));
    const otherNotifications=await c.data(await c.http(c.edge+'/api/notifications?userId='+a.id,'GET',b.token));
    assert.equal(otherStats.userId,b.id);assert.equal(otherStats.xp,0);assert.equal(otherHistory.history.total,0);assert.equal(otherNotifications.length,0);
    const ownedMessage=(await c.data(await c.http(c.edge+'/api/notifications','GET',a.token)))[0];
    assert.equal((await c.http(c.edge+'/api/notifications/'+ownedMessage.id+'/read','PUT',b.token)).status,404);
    actors={a,b};
    await evidence('mission',{player,rewards,compliance:progress.compliance,volume:analytics.summary.volumeKgReps,alerts,
      otherAccount:{xp:otherStats.xp,history:otherHistory.history.total,notifications:otherNotifications.length}});
  });

  it('#23 incumplimiento y recuperación diarios persisten una vez incluso al revisar y reiniciar',async()=>{
    const c=context(),a=await fresh(),day=new Date(new Date(c.today+'T12:00:00Z').getTime()-2*86400000).toISOString().slice(0,10);
    await scheduled(a,day);
    async function review(){
      const code="from progress.adapters.config import Settings; from progress.adapters.database import Database; from progress.adapters.remote import Remote; from progress.core.service import ProgressService; from datetime import datetime,timezone; import sys; s=Settings.load(); assert '/progress16_test' in s.database_url; db=Database(s.database_url); db.open(); remote=Remote(s); ProgressService(db.uow,remote,lambda:datetime.now(timezone.utc)).review(sys.argv[1]); remote.close(); db.close()";
      const process=c.launch(c.env.NOTIF_TEST_PYTHON,['-c',code,a.id],'t23-review-'+randomUUID()+'.log',{cwd:c.env.NOTIF_TEST_PROGRESS_ROOT,env:c.progressEnv});assert.equal((await once(process,'exit'))[0],0);
    }
    await review();await review();await c.restartService('progress');await review();
    await c.wait(async()=>(await sql('GAME','SELECT hp FROM game_players WHERE user_id=$1',[a.id]))[0].hp===85);
    const missedDays=await n('GAME','SELECT COUNT(*) AS n FROM game_missed_days WHERE user_id=$1',[a.id]);
    const missedEvents=await n('PROGRESS',"SELECT COUNT(*) AS n FROM progress_outbox WHERE event_type='progress.missed' AND data->>'userId'=$1",[a.id]);
    assert.equal(missedDays,1);assert.equal(missedEvents,1);
    assert.equal(await n('PROGRESS',"SELECT COUNT(*) AS n FROM progress_reviewed_days WHERE user_id=$1 AND result='MISSED'",[a.id]),1);
    const recovered=await c.data(await c.http(c.edge+'/api/player/recover','POST',a.token));assert.equal(recovered.hp,100);
    const repeatStatus=(await c.http(c.edge+'/api/player/recover','POST',a.token)).status;assert.equal(repeatStatus,409);
    const state=(await sql('GAME','SELECT hp,last_recovery_date::text AS day FROM game_players WHERE user_id=$1',[a.id]))[0];
    assert.equal(state.hp,100);assert.equal(state.day,recovered.lastRecoveryDate);
    recoveryActor=a;
    await evidence('recovery',{missedDays,missedEvents,hpBeforeRecovery:85,hpAfterRecovery:state.hp,repeatStatus,recoveryDatePersisted:state.day===recovered.lastRecoveryDate});
  });

  it('#23 sesión revocada o vencida es rechazada por los cuatro servicios, sin afectar otra cuenta',async()=>{
    const c=context(),a=await fresh(),b=await fresh();
    const routes=[c.authUrl+'/internal/auth/validate',c.edge+'/api/player/stats',c.gameUrl+'/api/player/stats',
      c.edge+'/api/progression',c.progressUrl+'/api/progression',c.edge+'/api/notifications',c.url+'/api/notifications',
      c.edge+'/api/notifications/preferences',c.edge+'/api/player/rewards'];
    async function statuses(token){
      const values=[];
      for(const route of routes){const response=await c.http(route,'GET',token);values.push(response.status);await response.arrayBuffer();}
      return values;
    }
    assert.deepEqual(await statuses(a.token),Array(9).fill(200));
    assert.equal((await c.http(c.edge+'/api/auth/logout','POST',a.token)).status,204);
    const revoked=await statuses(a.token);assert.deepEqual(revoked,Array(9).fill(401));
    assert.equal(await n('AUTH','SELECT COUNT(*) AS n FROM auth_sessions WHERE user_id=$1 AND revoked_at IS NOT NULL',[a.id]),1);
    const otherAccountStatus=(await c.http(c.edge+'/api/player/stats','GET',b.token)).status;assert.equal(otherAccountStatus,200);
    await sql('AUTH',"UPDATE auth_sessions SET created_at=CURRENT_TIMESTAMP-INTERVAL '2 hours',expires_at=CURRENT_TIMESTAMP-INTERVAL '1 second' WHERE user_id=$1",[b.id]);
    const expired=await statuses(b.token);assert.deepEqual(expired,Array(9).fill(401));
    revokedActor=a;expiredActor=b;
    await evidence('sessions',{revoked,expired,otherAccountStatus});
  });

  it('#23 consumidor temporalmente apagado recupera la misión y lectura sobrevive al reinicio',async()=>{
    const c=context(),a=await fresh(),{body}=await scheduled(a,c.today);await reserve(a,body.questId);
    const e=await closed(a,body.questId,20,100);
    await c.stopService('progress');
    try{
      await c.publish(e);await c.publish(e);
      await c.wait(async()=>await seen('GAME',e.eventId)===1&&await seen('NOTIFICATION',e.eventId)===1);
      assert.equal((await sql('PROGRESS','SELECT status FROM progress_sessions WHERE quest_id=$1',[body.questId]))[0].status,'PENDING');
      assert.ok((await c.http(c.edge+'/api/progression','GET',a.token)).status>=500);
    }finally{await c.restartService('progress');}
    await allSeen(e.eventId);
    const redelivery={...e,eventId:randomUUID()};await c.publish(redelivery);await allSeen(redelivery.eventId);
    const rewards=await n('GAME','SELECT COUNT(*) AS n FROM game_rewards WHERE quest_id=$1',[body.questId]);
    const sessions=await n('PROGRESS',"SELECT COUNT(*) AS n FROM progress_sessions WHERE quest_id=$1 AND status='COMPLETED'",[body.questId]);
    const missionAlerts=await c.count('notification_messages',"owner_id=$1 AND type='MISSION'",[a.id]);
    assert.equal(rewards,1);assert.equal(sessions,1);assert.equal(missionAlerts,1);
    const message=(await c.data(await c.http(c.edge+'/api/notifications','GET',a.token)))[0];
    assert.equal((await c.http(c.edge+'/api/notifications/'+message.id+'/read','PUT',a.token)).status,204);
    const stamp=(await c.sql('SELECT read_at::text AS stamp FROM notification_messages WHERE id=$1',[message.id]))[0].stamp;
    await c.restartService('notification');
    const unreadAfterRestart=(await c.data(await c.http(c.edge+'/api/notifications/unread-count','GET',a.token))).unreadCount;
    assert.equal(unreadAfterRestart,0);assert.equal((await c.data(await c.http(c.edge+'/api/notifications','GET',a.token)))[0].read,true);
    assert.equal((await c.http(c.edge+'/api/notifications/'+message.id+'/read','PUT',a.token)).status,204);
    const secondStamp=(await c.sql('SELECT read_at::text AS stamp FROM notification_messages WHERE id=$1',[message.id]))[0].stamp;
    const deliveryInboxes=await Promise.all(['GAME','PROGRESS','NOTIFICATION'].map(k=>seen(k,e.eventId)));
    await evidence('restart',{rewards,sessions,missionAlerts,unreadAfterRestart,deliveryInboxes,readTimestampStable:stamp===secondStamp});
  });
  it('#23 pytest consulta HTTP y las cuatro bases reales antes de apagar los servicios',async()=>{
    const c=context();assert.ok(actors&&recoveryActor&&revokedActor&&expiredActor,'The preceding reference flows must pass');
    const python=c.env.T23_TEST_PYTHON??resolve(c.env.T23_REPORT_DIR,'../venv',process.platform==='win32'?'Scripts/python.exe':'bin/python');
    const child=c.launch(python,['-m','pytest',fileURLToPath(new URL('./test_live_services.py',import.meta.url)),'-q',
      '--junitxml='+resolve(c.env.T23_REPORT_DIR,'live-pytest.xml')],'t23-live-pytest.log',{env:{...c.env,
      T23_LIVE_USER:actors.a.id,T23_LIVE_TOKEN:actors.a.token,T23_OTHER_USER:actors.b.id,T23_OTHER_TOKEN:actors.b.token,
      T23_RECOVERY_USER:recoveryActor.id,T23_REVOKED_TOKEN:revokedActor.token,T23_EXPIRED_TOKEN:expiredActor.token,
      T23_GATEWAY_URL:c.edge,T23_AUTH_URL:c.authUrl,T23_GAME_URL:c.gameUrl,T23_PROGRESS_URL:c.progressUrl,T23_NOTIFICATION_URL:c.url,T23_DAY:c.today}});
    assert.equal((await once(child,'exit'))[0],0,'Live pytest failed; inspect target/t23-live-pytest.log');
  });

}
