import {it,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID,createHash} from 'node:crypto';
import {once} from 'node:events';
import {writeFile,readFile} from 'node:fs/promises';
import {resolve,dirname} from 'node:path';
import {createRequire} from 'node:module';
import {manifest,apply,stats,peek,replay} from '../events.mjs';
const require=createRequire(new URL('../../../services/notification-service/package.json',import.meta.url));
const pg=require('pg');
const names=['gamification-service','progress-service','notification-service'];
const alias={'gamification-service':'game','progress-service':'progress','notification-service':'notification'};
const tables={'gamification-service':'game_inbox','progress-service':'progress_inbox','notification-service':'notification_inbox'};
const hash=b=>createHash('sha256').update(b).digest('hex');
export const bootstrap=apply;
export function register(context){
  let gamePool,progressPool;
  function pools(){const c=context();if(!gamePool){gamePool=new pg.Pool({connectionString:c.env.NOTIF_TEST_GAME_DB_URL,connectionTimeoutMillis:3000});gamePool.on('error',()=>{});}if(!progressPool){progressPool=new pg.Pool({connectionString:c.env.NOTIF_TEST_PROGRESS_DB_URL,connectionTimeoutMillis:3000});progressPool.on('error',()=>{});}return {game:gamePool,progress:progressPool,notification:c.store.pool};}
  const query=(name,q,a=[])=>pools()[alias[name]].query(q,a);
  const inbox=async(name,id)=>Number((await query(name,`SELECT COUNT(*) AS n FROM ${tables[name]} WHERE event_id=$1`,[id])).rows[0].n);
  async function fresh(){const c=context(),a=await c.register();await c.data(await c.http(c.edge+'/api/notifications/preferences','PUT',a.token,{missionAlerts:true,recordAlerts:true,levelAlerts:true,stagnationAlerts:true,remindersEnabled:false,reminderTime:'08:00',timeZone:'America/Guayaquil'}));return a;}
  async function capture(name,id){
    const c=context(),conn=await c.broker.connect(),ch=await c.broker.channel(conn);let found;
    for(let n=0;n<40;n++){const m=await ch.get(manifest.consumers[name].queue,{noAck:false});if(!m)break;if(m.properties.messageId===id){found=m;break;}}
    if(!found){await conn.close();throw new Error('Expected held delivery not present for '+name);}
    return {message:found,close:async()=>{await ch.close();await conn.close();}};
  }
  async function reserve(user,quest){const c=context();assert.equal((await c.http(c.gameUrl+'/internal/gamification/reservations/'+quest,'PUT',null,{userId:user},{'X-Service-Token':c.config.secret})).status,200);}
  async function waitInbox(id){const c=context();await c.wait(async()=>(await Promise.all(names.map(n=>inbox(n,id)))).every(x=>x===1));}
  async function clearFailed(name,id){
    const c=context(),conn=await c.broker.connect();try{const ch=await c.broker.channel(conn),m=await ch.get(manifest.consumers[name].failedQueue,{noAck:false});assert.ok(m);assert.equal(m.properties.messageId,id);ch.ack(m);await ch.close();}finally{await conn.close();}
  }
  async function completionFixture(a,baseXp=100){
    const c=context(),scheduled=c.p(),e=c.root('training.scheduled',a.id,scheduled);
    c.snapshots.set(scheduled.questId,{userId:a.id,...scheduled});await c.publish(e);
    await c.wait(async()=>await inbox('progress-service',e.eventId)===1&&await inbox('notification-service',e.eventId)===1);
    await reserve(a.id,scheduled.questId);
    return c.root('training.completed',a.id,c.completed(c.today,scheduled.questId,20,baseXp));
  }
  after(async()=>{if(gamePool)await gamePool.end();if(progressPool)await progressPool.end();});

  it('#17 topología común se puede aplicar repetidamente con consumidores activos',async()=>{
    const c=context(),conn=await c.broker.connect();try{const ch=await c.broker.channel(conn);await apply(ch,c.config.exchange);await apply(ch,c.config.exchange);const result=await stats(ch);assert.equal(result.length,3);for(const r of result)assert.equal(r.queues.length,5);}finally{await conn.close();}
  });
  it('#17 Java: commit sin ack y reinicio conservan una sola recompensa',async()=>{
    const c=context(),a=await fresh(),e=await completionFixture(a);await c.wait(async()=>Number((await query('progress-service','SELECT COUNT(*) AS n FROM progress_sessions WHERE quest_id=$1',[e.data.questId])).rows[0].n)===1);
    await c.stopService('game');await c.publish(e);
    const held=await capture('gamification-service',e.eventId),path=resolve('target/events17-java-commit.json');await writeFile(path,held.message.content);
    try{
      const classes=resolve(dirname(c.env.NOTIF_TEST_GAME_JAR),'test-classes');
      const probe=c.launch(c.env.NOTIF_TEST_JAVA,['-Dloader.main=com.level_and_lift.game.CommitProbe','-Dloader.path='+classes,'-cp',c.env.NOTIF_TEST_GAME_JAR,'org.springframework.boot.loader.launch.PropertiesLauncher',path,
        ...c.ds(c.env.NOTIF_TEST_GAME_DB_URL),'--spring.main.web-application-type=none','--game.messaging-enabled=false','--game.reconcile-enabled=false'],'events17-java-probe.log',{env:{...c.env,EVENTS17_GAME_DB_URL:c.env.NOTIF_TEST_GAME_DB_URL}});
      assert.equal((await once(probe,'exit'))[0],0,'real Java use case commit probe');assert.equal(await inbox('gamification-service',e.eventId),1);
    }finally{await held.close();await c.restartService('game');}
    await waitInbox(e.eventId);await c.publish(e);await c.wait(async()=>Number((await query('gamification-service','SELECT COUNT(*) AS n FROM game_rewards WHERE quest_id=$1',[e.data.questId])).rows[0].n)===1);
    assert.equal((await query('gamification-service','SELECT xp FROM game_players WHERE user_id=$1',[a.id])).rows[0].xp,100);
  });
  it('#17 Python: proyección confirmada sin ack se recupera sin sumar otra estadística',async()=>{
    const c=context(),a=await fresh();await c.stopService('progress');const e=c.root('training.scheduled',a.id,c.p({scheduledDate:c.future}));await c.publish(e);const held=await capture('progress-service',e.eventId),path=resolve('target/events17-python-commit.json');await writeFile(path,held.message.content);
    try{
      const code="from progress.adapters.config import Settings; from progress.adapters.database import Database; from progress.adapters.remote import Remote; from progress.adapters.codec import decode; from progress.core.service import ProgressService; from datetime import datetime,timezone; from pathlib import Path; import sys; s=Settings.load(); assert '/progress16_test' in s.database_url; db=Database(s.database_url); db.open(); remote=Remote(s); ProgressService(db.uow,remote,lambda:datetime.now(timezone.utc)).consume(decode(Path(sys.argv[1]).read_bytes())); remote.close(); db.close()";
      const probe=c.launch(c.env.NOTIF_TEST_PYTHON,['-c',code,path],'events17-python-probe.log',{cwd:c.env.NOTIF_TEST_PROGRESS_ROOT,env:c.progressEnv});assert.equal((await once(probe,'exit'))[0],0);assert.equal(await inbox('progress-service',e.eventId),1);
    }finally{await held.close();await c.restartService('progress');}
    await c.publish(e);await c.wait(async()=>await inbox('progress-service',e.eventId)===1);
    assert.equal(Number((await query('progress-service','SELECT COUNT(*) AS n FROM progress_sessions WHERE user_id=$1',[a.id])).rows[0].n),1);
  });
  it('#17 Node: alerta confirmada sin ack sigue siendo única después del reinicio',async()=>{
    const c=context(),a=await fresh();await c.stopService('notification');const e=c.root('player.level-up',a.id,{level:2,questId:randomUUID()});await c.publish(e);const held=await capture('notification-service',e.eventId);
    try{await c.consume(JSON.parse(held.message.content));assert.equal(await inbox('notification-service',e.eventId),1);}finally{await held.close();await c.restartService('notification');}
    await c.publish(e);await c.wait(async()=>await c.count('notification_messages','owner_id=$1',[a.id])===1);
    assert.equal((await c.data(await c.http(c.edge+'/api/notifications/unread-count','GET',a.token))).unreadCount,1);
  });
  it('#17 pendientes en los tres consumidores sobreviven al apagado y se aplican una vez',async()=>{
    const c=context(),a=await fresh(),e=await completionFixture(a,1000);
    await Promise.all(['game','progress','notification'].map(c.stopService));await c.publish(e);await c.publish(e);
    await Promise.all(['progress','game','notification'].map(c.restartService));await waitInbox(e.eventId);
    await c.wait(async()=>await c.count('notification_messages',"owner_id=$1 AND type='LEVEL'",[a.id])===1);
    assert.equal(Number((await query('gamification-service','SELECT COUNT(*) AS n FROM game_rewards WHERE quest_id=$1',[e.data.questId])).rows[0].n),1);
    assert.equal(Number((await query('progress-service','SELECT COUNT(*) AS n FROM progress_sessions WHERE user_id=$1',[a.id])).rows[0].n),1);
    assert.equal(await c.count('notification_messages',"owner_id=$1 AND type='MISSION'",[a.id]),1);
  });
  it('#17 versión inválida es observable en cada fallido y el siguiente evento válido avanza',async()=>{
    const c=context(),a=await fresh(),e=await completionFixture(a),bad={...e,eventId:randomUUID(),version:99};
    await c.publish(bad);await c.publish(e);await waitInbox(e.eventId);
    for(const name of names){
      await c.wait(async()=>{const conn=await c.broker.connect();try{const ch=await c.broker.channel(conn);return (await ch.checkQueue(manifest.consumers[name].failedQueue)).messageCount>0;}finally{await conn.close();}});
      const conn=await c.broker.connect();let info;try{info=await peek(await c.broker.channel(conn),name);}finally{await conn.close();}
      assert.equal(info.eventId,bad.eventId);assert.equal(info.consumer,name);assert.equal(info.category,'permanent');assert.equal(info.retries,1);assert.equal(info.originalRoutingKey,'training.completed');assert.equal(await inbox(name,bad.eventId),0);await clearFailed(name,bad.eventId);
    }
  });
  it('#17 tres reintentos agotados se pueden reparar y reprocesar solo en su consumidor',async()=>{
    const c=context(),a=await fresh(),qid=randomUUID(),body=c.completed(c.today,qid,20,100);body.revision=8;const e=c.root('training.completed',a.id,body);await c.publish(e);
    for(const name of names){
      await c.wait(async()=>{const conn=await c.broker.connect();try{return (await (await c.broker.channel(conn)).checkQueue(manifest.consumers[name].failedQueue)).messageCount>0;}finally{await conn.close();}},50000);
      const conn=await c.broker.connect();let info;try{info=await peek(await c.broker.channel(conn),name);}finally{await conn.close();}
      assert.equal(info.eventId,e.eventId);assert.equal(info.category,'exhausted');assert.equal(info.retries,4);assert.equal(await inbox(name,e.eventId),0);
    }
    c.snapshots.set(qid,{userId:a.id,...body});await reserve(a.id,qid);
    const auditPath=resolve('target/events17-replays.jsonl');
    // Replay only Java first: the other consumers' failed deliveries must remain waiting.
    let conn=await c.broker.connect();try{await replay(await c.broker.channel(conn),'gamification-service',e.eventId,{auditPath});}finally{await conn.close();}
    await c.wait(async()=>await inbox('gamification-service',e.eventId)===1);assert.equal(await inbox('progress-service',e.eventId),0);assert.equal(await inbox('notification-service',e.eventId),0);
    for(const name of names.slice(1)){conn=await c.broker.connect();try{await replay(await c.broker.channel(conn),name,e.eventId,{auditPath});}finally{await conn.close();}}
    await waitInbox(e.eventId);await c.publish(e);
    assert.equal((await query('gamification-service','SELECT xp FROM game_players WHERE user_id=$1',[a.id])).rows[0].xp,100);
    assert.equal(Number((await query('progress-service','SELECT COUNT(*) AS n FROM progress_sessions WHERE quest_id=$1',[qid])).rows[0].n),1);
    assert.equal(await c.count('notification_messages',"owner_id=$1 AND type='MISSION'",[a.id]),1);
    const lines=(await readFile(auditPath,'utf8')).trim().split('\n').map(JSON.parse).filter(x=>x.eventId===e.eventId);
    assert.equal(lines.length,3);assert.equal(new Set(lines.map(x=>x.sha256)).size,1);assert.equal(lines[0].sha256,hash(Buffer.from(JSON.stringify(e))));
  });
}
