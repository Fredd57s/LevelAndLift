import {describe,it,before,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {createServer} from 'node:http';
import {spawn,spawnSync} from 'node:child_process';
import {once} from 'node:events';
import {mkdirSync,openSync,closeSync} from 'node:fs';
import {resolve} from 'node:path';
import {setTimeout as sleep} from 'node:timers/promises';
import pg from 'pg';
import {settings} from '../src/adapters/config.js';
import {Store} from '../src/adapters/postgres.js';
import {migrate} from '../src/adapters/migrations.js';
import {importLegacy} from '../src/adapters/legacy.js';
import {Remote} from '../src/adapters/remote.js';
import {Broker,QUEUE,FAILED} from '../src/adapters/rabbit.js';
import {decode} from '../src/adapters/codec.js';
import {Notifications} from '../src/core/service.js';
import {DEFAULTS,localDay,stable,session,canonical,Failure} from '../src/core/model.js';
import {scheduled,envelope} from './helpers.js';
const env=process.env,active=!!env.NOTIF_TEST_DB_URL,today=localDay(new Date());
const events17=env.EVENTS17_ENABLED==='true'?await import('../../../infrastructure/rabbitmq/test/cross-consumers.mjs'):null;
const t23=env.T23_ENABLED==='true'?await import('../../../infrastructure/integration/t23/service-flows.mjs'):null;
const nextDay=d=>new Date(new Date(d+'T12:00:00Z').getTime()+86400000).toISOString().slice(0,10);
const future=nextDay(today),later=new Date(future+'T12:00:00-05:00');
async function wait(check,ms=60000){let last;const end=Date.now()+ms;while(Date.now()<end){try{if(await check())return;}catch(e){last=e;}await sleep(150);}throw new Error('Integration condition timed out: '+(last?.name??'false'));}
async function port(){const s=createServer();await new Promise(r=>s.listen(0,'127.0.0.1',r));const p=s.address().port;await new Promise(r=>s.close(r));return p;}
async function http(url,method='GET',token=null,body=undefined,extra={}){return fetch(url,{method,headers:{'Content-Type':'application/json','X-User-Id':randomUUID(),...(token?{Authorization:'Bearer '+token}:{}),...extra},body:body===undefined?undefined:JSON.stringify(body),signal:AbortSignal.timeout(15000)});}
function root(kind,user,data,overrides={}){return envelope(kind,data,user,{occurredAt:new Date().toISOString(),...overrides});}
function p(overrides={}){return scheduled({scheduledDate:today,...overrides});}
function completed(d,q,weight=20,xp=1000){return p({questId:q,revision:2,scheduledDate:d,status:'COMPLETED',completedAt:d+'T12:00:00-05:00',baseXp:xp,completionRate:1,exercises:[{name:'Squat',sets:3,reps:10,weightKg:weight,targetSets:3}]});}

describe('T16 con PostgreSQL/RabbitMQ y T13/T14/T15/Gateway reales',{skip:!active},()=>{
  let store,core,broker,config,peers,auth,game,progress,api,gateway,progressEnv,apiEnv,authUrl,gameUrl,url,edge,peerUrl,progressUrl,authPool,progressPool;
  const processes=[],handles=[],snapshots=new Map();
  function launch(command,args,log,options={}){const fd=openSync(resolve('target',log),'w');handles.push(fd);const child=spawn(command,args,{stdio:['ignore',fd,fd],windowsHide:true,...options});processes.push(child);return child;}
  async function stop(child){if(!child||child.exitCode!==null||child.signalCode!==null)return;const ended=once(child,'exit');let timer;child.kill('SIGTERM');try{await Promise.race([ended,new Promise(r=>{timer=setTimeout(()=>{child.kill('SIGKILL');r();},15000);})]);}finally{clearTimeout(timer);}}
  async function java(jar,args,log){return launch(env.NOTIF_TEST_JAVA,['-jar',jar,...args],log);}
  function ds(uri){const u=new URL(uri);return ['--spring.datasource.url=jdbc:postgresql://'+u.host+u.pathname+'?connectTimeout=2&socketTimeout=3','--spring.datasource.username=notification16','--spring.datasource.password='+env.NOTIF_TEST_PASSWORD,'--spring.flyway.user=notification16','--spring.flyway.password='+env.NOTIF_TEST_PASSWORD,'--spring.datasource.hikari.connection-timeout=1000'];}
  const sql=async(q,args=[])=> (await store.pool.query(q,args)).rows;
  const count=async(table,where='TRUE',args=[])=>Number((await sql(`SELECT COUNT(*) AS n FROM ${table} WHERE ${where}`,args))[0].n);
  const consume=e=>core.consume(decode(Buffer.from(JSON.stringify(e))));
  async function publish(e){const c=await broker.connect();try{const ch=await broker.channel(c);await ch.assertExchange(config.exchange,'topic',{durable:true});await broker.confirmed(ch,config.exchange,e.eventType,Buffer.from(JSON.stringify(e)),{messageId:e.eventId,type:e.eventType});}finally{await c.close();}}
  async function register(){const r=await http(edge+'/api/auth/register','POST',null,{username:'test_'+randomUUID().replaceAll('-','').slice(0,24),password:'test-password123'});assert.equal(r.status,201,await r.clone().text());const a=await r.json();await wait(async()=> (await http(gameUrl+'/api/player/stats','GET',a.token)).status===200);return a;}
  const data=async(r,status=200)=>{assert.equal(r.status,status,await r.clone().text());return r.json();};
  async function setPrefs(a,changes){return data(await http(edge+'/api/notifications/preferences','PUT',a.token,{...DEFAULTS,...changes}));}
  async function ready(origin){await wait(async()=> (await http(origin+'/health')).status===200);}
  async function docker(action,key){const name=env[key];assert.ok(name.startsWith('level-notif16-'));const child=spawn('docker',[action,name],{stdio:'ignore',windowsHide:true});assert.equal((await once(child,'exit'))[0],0);}
  async function queueCount(name){const c=await broker.connect();try{const ch=await broker.channel(c);return (await ch.checkQueue(name)).messageCount;}finally{await c.close();}}

  before(async()=>{
    assert.equal(new URL(env.NOTIF_TEST_DB_URL).pathname,'/notification16_test');mkdirSync('target',{recursive:true});
    peers=createServer(async(req,res)=>{
      if(req.headers['x-service-token']!==env.NOTIF_TEST_TOKEN){res.writeHead(403).end();return;}
      let value;
      const quest=/^\/internal\/training\/quests\/([^/]+)\/projection$/.exec(req.url);
      const day=/^\/internal\/training\/users\/([^/]+)\/days\/([\d-]+)$/.exec(req.url);
      if(quest)value=snapshots.get(quest[1]);
      if(day)value={userId:day[1],date:day[2],finalized:true,sessions:[...snapshots.values()].filter(s=>s.userId===day[1]&&s.scheduledDate===day[2])};
      res.writeHead(value?200:503,{'Content-Type':'application/json'}).end(JSON.stringify(value??{message:'not available'}));
    });await new Promise(r=>peers.listen(0,'127.0.0.1',r));peerUrl='http://127.0.0.1:'+peers.address().port;
    const ports=await Promise.all([port(),port(),port(),port(),port()]);
    [authUrl,gameUrl,progressUrl,url,edge]=ports.map(p=>'http://127.0.0.1:'+p);
    config={...settings(),databaseUrl:env.NOTIF_TEST_DB_URL,authUrl,trainingUrl:peerUrl,secret:env.NOTIF_TEST_TOKEN};
    await migrate(config.databaseUrl);store=new Store(config.databaseUrl);broker=new Broker(config);
    core=new Notifications({store,training:new Remote(config),clock:{now:()=>new Date(later)}});
    authPool=new pg.Pool({connectionString:env.NOTIF_TEST_AUTH_DB_URL,connectionTimeoutMillis:3000});authPool.on('error',()=>{});
    progressPool=new pg.Pool({connectionString:env.NOTIF_TEST_PROGRESS_DB_URL,connectionTimeoutMillis:3000});progressPool.on('error',()=>{});
    if(events17){const c=await broker.connect();try{const ch=await broker.channel(c);await events17.bootstrap(ch,config.exchange);}finally{await c.close();}}
    auth=await java(env.NOTIF_TEST_AUTH_JAR,[...ds(env.NOTIF_TEST_AUTH_DB_URL),'--server.port='+ports[0],'--auth.broker.host=127.0.0.1','--auth.broker.port='+env.RABBITMQ_PORT,'--auth.broker.username=notification16','--auth.broker.password='+env.NOTIF_TEST_PASSWORD],'auth.log');await ready(authUrl);
    game=await java(env.NOTIF_TEST_GAME_JAR,[...ds(env.NOTIF_TEST_GAME_DB_URL),'--server.port='+ports[1],'--game.auth-url='+authUrl,'--game.progress-url='+progressUrl,'--game.training-url='+peerUrl,'--game.internal-token='+env.NOTIF_TEST_TOKEN,'--game.reconcile-enabled=false','--game.broker.host=127.0.0.1','--game.broker.port='+env.RABBITMQ_PORT,'--game.broker.user=notification16','--game.broker.password='+env.NOTIF_TEST_PASSWORD],'game.log');await ready(gameUrl);
    progressEnv={...env,PROGRESS_DATABASE_URL:env.NOTIF_TEST_PROGRESS_DB_URL,PROGRESS_MIGRATION_DATABASE_URL:env.NOTIF_TEST_PROGRESS_DB_URL,PROGRESS_RUN_MIGRATIONS:'true',PROGRESS_DAILY_ENABLED:'false',PROGRESS_MESSAGING_ENABLED:'true',PROGRESS_INTERNAL_TOKEN:env.NOTIF_TEST_TOKEN,AUTH_URL:authUrl,TRAINING_URL:peerUrl,AI_URL:peerUrl};
    progress=launch(env.NOTIF_TEST_PYTHON,['-m','uvicorn','progress.app:create_app','--factory','--host','127.0.0.1','--port',String(ports[2])],'progress.log',{cwd:env.NOTIF_TEST_PROGRESS_ROOT,env:progressEnv});await ready(progressUrl);
    apiEnv={...env,NOTIFICATION_DATABASE_URL:config.databaseUrl,NOTIFICATION_PORT:String(ports[3]),AUTH_URL:authUrl,TRAINING_URL:peerUrl,NOTIFICATION_INTERNAL_TOKEN:config.secret,NOTIFICATION_MESSAGING_ENABLED:'true',NOTIFICATION_REMINDERS_ENABLED:'true'};
    api=launch(process.execPath,['src/main.js'],'notification.log',{env:apiEnv});await ready(url);
    gateway=await java(env.NOTIF_TEST_GATEWAY_JAR,['--server.port='+ports[4],'--gateway.mode=services','--gateway.auth='+authUrl,'--gateway.gamification='+gameUrl,'--gateway.progress='+progressUrl,'--gateway.notification='+url,'--gateway.validation-timeout=3s'],'gateway.log');await ready(edge);
    await wait(async()=>{try{await queueCount(QUEUE);return true;}catch{return false;}});
  });
  after(async()=>{for(const child of [...processes].reverse())await stop(child);for(const fd of handles)closeSync(fd);if(store)await store.close();if(authPool)await authPool.end();if(progressPool)await progressPool.end();if(peers)await new Promise(r=>peers.close(r));});

  async function restartService(name){
    const old={game,progress,notification:api}[name];if(!old)throw new Error('Unknown test consumer');
    await stop(old);
    const child=launch(old.spawnfile,old.spawnargs.slice(1),'events17-'+name+'-'+Date.now()+'.log',{
      env:name==='progress'?progressEnv:name==='notification'?apiEnv:env,
      ...(name==='progress'?{cwd:env.NOTIF_TEST_PROGRESS_ROOT}:{})});
    if(name==='game')game=child;else if(name==='progress')progress=child;else api=child;
    await ready(name==='game'?gameUrl:name==='progress'?progressUrl:url);
  }
  const context=()=>({store,core,broker,config,env,snapshots,sql,count,consume,publish,register,http,data,root,p,completed,today,future,later,wait,
    authUrl,gameUrl,progressUrl,url,edge,progressEnv,launch,ds,
    stopService:name=>stop({game,progress,notification:api}[name]),restartService});
  if(events17)events17.register(context);
  if(t23)t23.register(context);

  it('propietario, conteo, lectura idempotente y revocación a través del Gateway',async()=>{
    const a=await register(),b=await register(),e=root('player.level-up',a.id,{level:2,questId:randomUUID()});await publish(e);await publish(e);
    await wait(async()=>await count('notification_messages','owner_id=$1',[a.id])===1);
    const list=await data(await http(edge+'/api/notifications?userId='+b.id,'GET',a.token));assert.equal(list.length,1);assert.equal(list[0].ownerId,a.id);
    assert.deepEqual(await data(await http(edge+'/api/notifications/unread-count','GET',a.token)),{unreadCount:1});
    assert.equal((await http(edge+`/api/notifications/${list[0].id}/read`,'PUT',b.token)).status,404);
    assert.equal((await http(edge+`/api/notifications/${list[0].id}/read`,'PUT',a.token)).status,204);
    assert.equal((await http(edge+`/api/notifications/${list[0].id}/read`,'PUT',a.token)).status,204);
    assert.deepEqual(await data(await http(edge+'/api/notifications/unread-count','GET',a.token)),{unreadCount:0});
    assert.deepEqual(await data(await http(edge+'/api/notifications','GET',b.token)),[]);
    assert.equal((await http(url+'/api/notifications')).status,401);assert.equal((await http(edge+'/internal/notification/jobs','GET',a.token)).status,404);
    assert.equal((await http(edge+'/api/auth/logout','POST',a.token)).status,204);assert.equal((await http(url+'/api/notifications','GET',a.token)).status,401);
    await authPool.query('UPDATE auth_sessions SET created_at=CURRENT_TIMESTAMP-INTERVAL \'2 hours\',expires_at=CURRENT_TIMESTAMP-INTERVAL \'1 second\' WHERE user_id=$1',[b.id]);
    assert.equal((await http(url+'/api/notifications','GET',b.token)).status,401);
  });
  it('preferencias y reentregas concurrentes respetan claves de negocio',async()=>{
    const a=await register(),q=randomUUID();await setPrefs(a,{levelAlerts:false,remindersEnabled:false});
    const events=Array.from({length:12},()=>root('player.level-up',a.id,{level:2,questId:q}));await Promise.all(events.map(consume));
    assert.equal(await count('notification_effects','owner_id=$1',[a.id]),1);assert.equal(await count('notification_messages','owner_id=$1',[a.id]),0);
    await setPrefs(a,{remindersEnabled:false});await consume(root('player.level-up',a.id,{level:2,questId:q}));assert.equal(await count('notification_messages','owner_id=$1',[a.id]),0);
    const r=await http(edge+'/api/notifications/preferences','PUT',a.token,{...DEFAULTS,reminderTime:'99:00'});assert.equal(r.status,400);
  });
  it('misión, nivel y récord llegan desde el productor T14 real sin duplicados',async()=>{
    const a=await register();await setPrefs(a,{remindersEnabled:false});
    for(const [i,weight] of [20,30].entries()){
      const initial=p(),q=initial.questId;snapshots.set(q,{userId:a.id,...initial});await publish(root('training.scheduled',a.id,initial));
      assert.equal((await http(gameUrl+`/internal/gamification/reservations/${q}`,'PUT',null,{userId:a.id},{'X-Service-Token':config.secret})).status,200);
      const done=completed(today,q,weight);snapshots.set(q,{userId:a.id,...done});const e=root('training.completed',a.id,done);await publish(e);await publish(e);
      await wait(async()=>await count('notification_messages',"owner_id=$1 AND type='MISSION'",[a.id])===i+1);
    }
    await wait(async()=>await count('notification_messages',"owner_id=$1 AND type='RECORD'",[a.id])===1);
    assert.equal(await count('notification_messages',"owner_id=$1 AND type='LEVEL'",[a.id]),1);
    assert.equal(await count('notification_messages','owner_id=$1',[a.id]),4);
  });
  it('alerta de estancamiento llega desde la outbox real de T15',async()=>{
    const a=await register();await setPrefs(a,{remindersEnabled:false});const monday=new Date(today+'T12:00:00Z');monday.setUTCDate(monday.getUTCDate()-(monday.getUTCDay()+6)%7);
    for(const weeks of [3,2,1]){
      const d=new Date(monday);d.setUTCDate(d.getUTCDate()-7*weeks);const day=d.toISOString().slice(0,10),initial=p({scheduledDate:day}),q=initial.questId;
      await publish(root('training.scheduled',a.id,initial));
      assert.equal((await http(gameUrl+`/internal/gamification/reservations/${q}`,'PUT',null,{userId:a.id},{'X-Service-Token':config.secret})).status,200);
      const done=completed(day,q,0,100);snapshots.set(q,{userId:a.id,...done});await publish(root('training.completed',a.id,done));
    }
    await wait(async()=>Number((await progressPool.query("SELECT COUNT(*) AS n FROM progress_sessions WHERE user_id=$1 AND status='COMPLETED'",[a.id])).rows[0].n)===3);
    const code="from progress.adapters.config import Settings; from progress.adapters.database import Database; from progress.adapters.remote import Remote; from progress.core.service import ProgressService; from datetime import datetime,timezone; import sys; s=Settings.load(); db=Database(s.database_url); db.open(); remote=Remote(s); ProgressService(db.uow,remote,lambda:datetime.now(timezone.utc)).review(sys.argv[1]); remote.close(); db.close()";
    const driver=launch(env.NOTIF_TEST_PYTHON,['-c',code,a.id],'progress-review.log',{cwd:env.NOTIF_TEST_PROGRESS_ROOT,env:progressEnv});assert.equal((await once(driver,'exit'))[0],0);
    await wait(async()=>await count('notification_messages',"owner_id=$1 AND type='STAGNATION'",[a.id])===1);
    const produced=(await progressPool.query("SELECT event_id, data, to_char(occurred_at AT TIME ZONE 'UTC','YYYY-MM-DD\"T\"HH24:MI:SS.US')||'+00:00' AS original_at FROM progress_outbox WHERE event_type='progress.stagnated' AND data->>'userId'=$1",[a.id])).rows[0];
    await publish({eventId:produced.event_id,eventType:'progress.stagnated',source:'progress-service',version:1,occurredAt:produced.original_at,data:produced.data});
    // Replay retains the producer timestamp and eventId, including microseconds.
    await sleep(600);assert.equal(await count('notification_messages',"owner_id=$1 AND type='STAGNATION'",[a.id]),1);
  });
  it('recordatorio automático confirma T03 y no se repite al reanudar',async()=>{
    const a=await register();await setPrefs(a,{reminderTime:'00:00'});const initial=p();snapshots.set(initial.questId,{userId:a.id,...initial});await publish(root('training.scheduled',a.id,initial));
    await wait(async()=>await count('notification_messages',"owner_id=$1 AND type='REMINDER'",[a.id])===1);
    const pauseId=randomUUID();await publish(root('training.paused',a.id,{pauseId,start:today,end:null,reason:'HEALTH',sessions:[{...initial,revision:2,status:'PAUSED'}]}));
    snapshots.set(initial.questId,{userId:a.id,...initial,revision:3});await publish(root('training.resumed',a.id,{pauseId,resumedOn:today,sessions:[{...initial,revision:3}]}));
    await wait(async()=>Number((await sql('SELECT revision FROM notification_sessions WHERE quest_id=$1',[initial.questId]))[0].revision)===3);
    assert.equal(await count('notification_messages',"owner_id=$1 AND type='REMINDER'",[a.id]),1);
    assert.equal((await sql('SELECT status FROM notification_reminders WHERE quest_id=$1',[initial.questId]))[0].status,'SENT');
  });
  it('cancelación, pausa, cierre y reprogramación invalidan pendientes',async()=>{
    const a=await register();
    for(const state of ['CANCELLED','PAUSED','COMPLETED','RESCHEDULED']){
      const initial=p({scheduledDate:future});await consume(root('training.scheduled',a.id,initial));
      const changed={...initial,revision:2,status:state==='RESCHEDULED'?'PENDING':state,scheduledDate:state==='RESCHEDULED'?nextDay(future):future};
      if(state==='PAUSED')await consume(root('training.paused',a.id,{pauseId:randomUUID(),sessions:[changed]}));
      else await consume(root(state==='COMPLETED'?'training.completed':state==='CANCELLED'?'training.cancelled':'training.rescheduled',a.id,changed));
      assert.equal((await sql('SELECT status FROM notification_reminders WHERE quest_id=$1 AND scheduled_date=$2',[initial.questId,future]))[0].status,'CANCELLED');
    }
  });
  it('T03 actualizado o caído evita recordatorios obsoletos',async()=>{
    const a=await register(),initial=p({scheduledDate:future});await consume(root('training.scheduled',a.id,initial));let job=(await sql('SELECT id FROM notification_reminders WHERE quest_id=$1',[initial.questId]))[0];
    assert.equal(await core.deliver(a.id,job.id),'deferred');assert.equal((await sql('SELECT attempts FROM notification_reminders WHERE id=$1',[job.id]))[0].attempts,1);
    snapshots.set(initial.questId,{userId:a.id,...initial,revision:2,status:'COMPLETED'});assert.equal(await core.deliver(a.id,job.id),'cancelled');
    assert.equal(await count('notification_messages',"owner_id=$1 AND type='REMINDER'",[a.id]),0);
    const other=p({scheduledDate:future});await consume(root('training.scheduled',a.id,other));snapshots.set(other.questId,{userId:a.id,...other});job=(await sql('SELECT id FROM notification_reminders WHERE quest_id=$1',[other.questId]))[0];
    await Promise.all(Array.from({length:12},()=>core.deliver(a.id,job.id)));assert.equal(await count('notification_messages',"owner_id=$1 AND type='REMINDER'",[a.id]),1);
  });
  it('conteo incluye pendientes fuera de la página de 100',async()=>{
    const a=await register();for(let n=2;n<107;n++)await consume(root('player.level-up',a.id,{level:n,questId:randomUUID()}));
    assert.equal((await data(await http(edge+'/api/notifications','GET',a.token))).length,100);assert.equal((await data(await http(edge+'/api/notifications/unread-count','GET',a.token))).unreadCount,105);
  });
  it('rollback de un aviso fallido también revierte inbox y efecto',async()=>{
    const a=await register(),e=root('player.level-up',a.id,{level:2,questId:randomUUID()});
    await sql("ALTER TABLE notification_messages ADD CONSTRAINT deny_test_message CHECK(owner_id<>'"+a.id+"')");
    try{await assert.rejects(consume(e));assert.equal(await count('notification_inbox','event_id=$1',[e.eventId]),0);assert.equal(await count('notification_effects','owner_id=$1',[a.id]),0);}
    finally{await sql('ALTER TABLE notification_messages DROP CONSTRAINT deny_test_message');}
    await consume(e);assert.equal(await count('notification_messages','owner_id=$1',[a.id]),1);
  });
  it('mensaje incompatible aislado y otro válido sigue avanzando',async()=>{
    const a=await register(),e=root('player.level-up',a.id,{level:2,questId:randomUUID()},{version:2});
    await publish(e);await publish(root('player.level-up',a.id,{level:2,questId:randomUUID()}));await wait(async()=>await count('notification_messages','owner_id=$1',[a.id])===1);
    await wait(async()=>await queueCount(FAILED)>=1);const conn=await broker.connect();try{const ch=await broker.channel(conn),msg=await ch.get(FAILED,{noAck:false});assert.equal(msg.properties.messageId,e.eventId);ch.ack(msg);await ch.close();}finally{await conn.close();}
  });
  it('agotamiento de tres reintentos queda durable en fallidos',async()=>{
    const a=await register(),e=root('training.scheduled',a.id,p({revision:8,scheduledDate:future}));await publish(e);await wait(async()=>await queueCount(FAILED)>=1,45000);
    const c=await broker.connect();try{const ch=await broker.channel(c),msg=await ch.get(FAILED,{noAck:false});assert.equal(msg.properties.messageId,e.eventId);assert.equal(msg.properties.headers['notification-retry-count'],4);ch.ack(msg);await ch.close();}finally{await c.close();}
    assert.equal(await count('notification_inbox','event_id=$1',[e.eventId]),0);
  });
  it('bandeja y entrega encolada sobreviven a reinicios de consumidor y broker',async()=>{
    const a=await register();await stop(api);const e=root('player.level-up',a.id,{level:2,questId:randomUUID()});await publish(e);
    await docker('stop','NOTIF_TEST_RABBIT_CONTAINER');await docker('start','NOTIF_TEST_RABBIT_CONTAINER');await wait(async()=>{try{await queueCount(QUEUE);return true;}catch{return false;}});
    api=launch(process.execPath,['src/main.js'],'notification-restarted.log',{env:apiEnv});await ready(url);
    await wait(async()=>await count('notification_messages','owner_id=$1',[a.id])===1);await publish(e);await sleep(700);assert.equal(await count('notification_messages','owner_id=$1',[a.id]),1);
    assert.equal((await data(await http(edge+'/api/notifications','GET',a.token))).length,1);
  });
  it('importación conserva ID, texto, lectura y precisión temporal; replay histórico se suprime',async()=>{
    const user=randomUUID().toUpperCase(),schema='legacy_'+randomUUID().replaceAll('-',''),id='legacy-opaque-'+randomUUID(),q=randomUUID(),cutoff=new Date().toISOString();
    await sql(`CREATE SCHEMA ${schema}`);await sql(`CREATE TABLE ${schema}.players(id VARCHAR PRIMARY KEY)`);await sql(`CREATE TABLE ${schema}.inbox_messages(id VARCHAR PRIMARY KEY,owner_id VARCHAR,message VARCHAR,created_at TIMESTAMPTZ,"read" BOOLEAN)`);await sql(`CREATE TABLE ${schema}.routine_quests(id VARCHAR PRIMARY KEY,owner_id VARCHAR,name VARCHAR,status VARCHAR,scheduled_date DATE)`);
    await sql(`INSERT INTO ${schema}.players VALUES($1)`,[user]);await sql(`INSERT INTO ${schema}.inbox_messages VALUES($1,$2,' Texto histórico ','2026-01-01T12:00:00.123456Z',TRUE)`,[id,user]);await sql(`INSERT INTO ${schema}.routine_quests VALUES($1,$2,'Piernas','PENDING',$3)`,[q,user,future]);
    const source=new URL(config.databaseUrl);source.searchParams.set('options','-csearch_path='+schema);
    assert.equal((await importLegacy(store,source.href,cutoff)).messages,1);assert.equal((await importLegacy(store,source.href,cutoff)).messages,1);
    const m=(await sql("SELECT id,owner_id,message,is_read,to_char(created_at AT TIME ZONE 'UTC','YYYY-MM-DD HH24:MI:SS.US') AS ts FROM notification_messages WHERE id=$1",[id]))[0];
    assert.equal(m.id,id);assert.equal(m.owner_id,user);assert.equal(m.message,' Texto histórico ');assert.equal(m.is_read,true);assert.equal(m.ts,'2026-01-01 12:00:00.123456');
    await consume(root('player.level-up',user,{level:2,questId:randomUUID()},{occurredAt:'2026-01-01T00:00:00Z'}));assert.equal(await count('notification_messages','owner_id=$1',[user]),1);
    const staged=randomUUID();await sql(`INSERT INTO ${schema}.players VALUES($1)`,[staged]);await sql(`INSERT INTO ${schema}.inbox_messages VALUES('zz-invalid',$1,NULL,NULL,FALSE)`,[staged]);await assert.rejects(importLegacy(store,source.href,cutoff));assert.equal(await count('notification_users','user_id=$1',[staged]),0);
    const upgrade='upgrade_'+randomUUID().replaceAll('-','');await sql(`CREATE SCHEMA ${upgrade}`);const dest=new URL(config.databaseUrl);dest.searchParams.set('options','-csearch_path='+upgrade);await migrate(dest.href,{target:1});
    const c=new pg.Client({connectionString:dest.href});await c.connect();try{await c.query('INSERT INTO notification_users(user_id,preferences) VALUES($1,$2)',[user,DEFAULTS]);}finally{await c.end();}await migrate(dest.href);assert.equal((await sql(`SELECT COUNT(*) AS n FROM ${upgrade}.notification_users`))[0].n,'1');
  });
  it('caída PostgreSQL falla de forma cerrada y recupera salud',async()=>{
    await docker('stop','NOTIF_TEST_PG_CONTAINER');try{assert.equal((await http(url+'/health')).status,503);}finally{await docker('start','NOTIF_TEST_PG_CONTAINER');}await ready(url);
  });
});
