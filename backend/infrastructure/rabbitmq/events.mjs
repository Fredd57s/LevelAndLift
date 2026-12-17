import amqp from 'amqplib';
import {readFile,writeFile,mkdir,open} from 'node:fs/promises';
import {resolve,dirname} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createHash,randomUUID} from 'node:crypto';
export const manifest=JSON.parse(await readFile(new URL('./topology.json',import.meta.url),'utf8'));
export const destinations=[
 'backend/services/gamification-service/src/main/resources/events-topology.json',
 'backend/services/progress-service/progress/adapters/events_topology.json',
 'backend/services/notification-service/src/adapters/events-topology.json'];
const root=fileURLToPath(new URL('../../../',import.meta.url));
export async function copies(mode='check'){
  const expected=JSON.stringify(manifest,null,2)+'\n';
  for(const target of destinations){
    const path=resolve(root,target);
    if(mode==='write')await writeFile(path,expected,'utf8');
    else if((await readFile(path,'utf8')).replace(/\r\n/g,'\n')!==expected)throw new Error('Consumer contract drift: '+target);
  }
  const vectors=JSON.stringify(JSON.parse(await readFile(new URL('./contract-vectors.json',import.meta.url),'utf8')),null,2)+'\n';
  for(const target of ['backend/services/gamification-service/src/test/resources/event-contract-vectors.json','backend/services/progress-service/tests/event_contract_vectors.json','backend/services/notification-service/test/event-contract-vectors.json']){
    const path=resolve(root,target);
    if(mode==='write')await writeFile(path,vectors,'utf8');
    else if((await readFile(path,'utf8')).replace(/\r\n/g,'\n')!==vectors)throw new Error('Event vector drift: '+target);
  }
  return {schemaVersion:manifest.schemaVersion,copies:destinations.length,vectorCopies:3,status:mode==='write'?'updated':'consistent'};
}
export function spec(name){const value=manifest.consumers[name];if(!value)throw new Error('Unknown consumer');return value;}
export async function connect(env=process.env){
  const c=await amqp.connect({hostname:env.RABBITMQ_HOST||'localhost',port:Number(env.RABBITMQ_PORT||5672),
    username:env.RABBITMQ_USER||'',password:env.RABBITMQ_PASSWORD||'',vhost:env.RABBITMQ_VHOST||manifest.vhost,heartbeat:10},{timeout:3000});
  c.on('error',()=>{});return c;
}
export async function confirmed(ch,exchange,key,body,properties={}){
  let returned=false,timer;const listener=()=>{returned=true;};ch.on('return',listener);
  try{
    await Promise.race([new Promise((res,rej)=>ch.publish(exchange,key,body,{...properties,mandatory:true,persistent:true,contentType:'application/json',contentEncoding:'UTF-8'},e=>e?rej(e):res())),
      new Promise((_,rej)=>{timer=setTimeout(()=>rej(new Error('Confirm timeout')),5000);})]);
    if(returned)throw new Error('Delivery has no route');
  }finally{clearTimeout(timer);ch.off('return',listener);}
}
export async function apply(ch,exchange=manifest.exchange){
  await ch.assertExchange(exchange,'topic',{durable:true});
  for(const s of Object.values(manifest.consumers)){
    await ch.assertExchange(s.deliveryExchange,'direct',{durable:true});await ch.assertExchange(s.failedExchange,'direct',{durable:true});
    await ch.assertQueue(s.queue,{durable:true});await ch.bindQueue(s.queue,s.deliveryExchange,'work');
    for(const key of s.bindings)await ch.bindQueue(s.queue,exchange,key);
    await ch.assertQueue(s.failedQueue,{durable:true});await ch.bindQueue(s.failedQueue,s.failedExchange,'failed');
    for(const [i,ttl] of manifest.retryDelaysMs.entries()){
      const q=s.queue+'.retry.'+(i+1);
      await ch.assertQueue(q,{durable:true,arguments:{'x-message-ttl':ttl,'x-dead-letter-exchange':s.deliveryExchange,'x-dead-letter-routing-key':'work'}});
      await ch.bindQueue(q,s.deliveryExchange,'retry.'+(i+1));
    }
  }
  return {consumers:Object.keys(manifest.consumers).length,exchange,status:'applied'};
}
export async function stats(ch){
  const result=[];
  for(const [name,s] of Object.entries(manifest.consumers)){
    const queues=[s.queue,...manifest.retryDelaysMs.map((_,i)=>s.queue+'.retry.'+(i+1)),s.failedQueue];
    const counts=[];for(const queue of queues){const row=await ch.checkQueue(queue);counts.push({queue,ready:row.messageCount});}
    result.push({consumer:name,queues:counts});
  }
  return result;
}
const uuid=s=>typeof s==='string'&&/^[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}$/i.test(s);
const sha=body=>createHash('sha256').update(body).digest('hex');
function safeHeader(value){if(value===undefined||value===null)return null;return String(value).slice(0,500);}
export function metadata(message){
  const h=message.properties.headers||{};
  return {eventId:uuid(h['x-event-id'])?h['x-event-id']:uuid(message.properties.messageId)?message.properties.messageId:'unparsed',transportMessageId:uuid(message.properties.messageId)?message.properties.messageId:null,sha256:sha(message.content),bytes:message.content.length,
    consumer:safeHeader(h['x-event-consumer']),category:safeHeader(h['x-event-failure-category']),reason:safeHeader(h['x-event-failure-reason']),
    retries:h['x-event-retry-count']??null,originalExchange:safeHeader(h['x-event-original-exchange']),originalRoutingKey:safeHeader(h['x-event-original-routing-key'])};
}
export async function peek(ch,name){
  const s=spec(name),m=await ch.get(s.failedQueue,{noAck:false});if(!m)return {consumer:name,empty:true};
  try{return metadata(m);}finally{ch.nack(m,false,true);await ch.close();}
}
export function replayEnvelope(body,name){
  if(body.length>manifest.maxBodyBytes)throw new Error('Oversized event');
  const e=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(body));
  const s=spec(name);
  const source=e.eventType?.startsWith('training.')?'training-service':e.eventType?.startsWith('player.')?'gamification-service':e.eventType?.startsWith('progress.')?'progress-service':'auth-service';
  if(e.version!==manifest.eventVersion||!s.bindings.includes(e.eventType)||e.source!==source||!uuid(e.eventId)||!uuid(e.data?.userId))throw new Error('Envelope incompatible with this consumer/version');
  if(typeof e.occurredAt!=='string'||!/(Z|[+-]\d\d:\d\d)$/.test(e.occurredAt)||!Number.isFinite(Date.parse(e.occurredAt)))throw new Error('Invalid original timestamp');
  return e;
}
async function audit(path,record){await mkdir(dirname(resolve(path)),{recursive:true});const f=await open(path,'a');try{await f.write(JSON.stringify(record)+'\n');await f.sync();}finally{await f.close();}}
export async function replay(ch,name,expectedId,{auditPath='target/events-replays.jsonl',exchange=manifest.exchange}={}){
  if(!uuid(expectedId))throw new Error('Explicit --event-id UUID is required');
  const s=spec(name),m=await ch.get(s.failedQueue,{noAck:false});if(!m)throw new Error('Failed queue is empty');
  let acknowledged=false;
  try{
    const e=replayEnvelope(m.content,name);
    if(e.eventId!==expectedId)throw new Error('Queue head differs from requested event; no message was removed');
    const replayId=randomUUID(),at=new Date().toISOString(),h={...m.properties.headers};
    h['x-event-retry-count']=0;h[s.retryHeader]=0;
    h['x-event-replay-id']=replayId;h['x-event-replayed-at']=at;
    h['x-event-replay-from-exchange']=safeHeader(h['x-event-original-exchange']);h['x-event-replay-from-routing-key']=safeHeader(h['x-event-original-routing-key']);
    h['x-event-original-exchange']=exchange;h['x-event-original-routing-key']=e.eventType;
    await confirmed(ch,s.deliveryExchange,'work',m.content,{headers:h,messageId:e.eventId,type:e.eventType});
    const record={at,replayId,consumer:name,eventId:e.eventId,sha256:sha(m.content),destination:s.queue};
    await audit(auditPath,record);
    ch.ack(m);acknowledged=true;await ch.close();return record;
  }finally{if(!acknowledged){ch.nack(m,false,true);await ch.close();}}
}
async function main(args){
  if(args[0]==='copies'){console.log(JSON.stringify(await copies(args[1]||'check')));return;}
  const c=await connect();
  try{
    const ch=await c.createConfirmChannel();ch.on('error',()=>{});let result;
    if(args[0]==='topology'&&args[1]==='apply')result=await apply(ch,process.env.RABBITMQ_EXCHANGE||manifest.exchange);
    else if(args[0]==='stats')result=await stats(ch);
    else if(args[0]==='peek')result=await peek(ch,args[1]);
    else if(args[0]==='replay'){
      const i=args.indexOf('--event-id'),a=args.indexOf('--audit');
      result=await replay(ch,args[1],i>=0?args[i+1]:undefined,{auditPath:a>=0?args[a+1]:undefined,exchange:process.env.RABBITMQ_EXCHANGE||manifest.exchange});
    }else throw new Error('Use: copies check|write; topology apply; stats; peek <consumer>; replay <consumer> --event-id <UUID> [--audit <path>]');
    console.log(JSON.stringify(result,null,2));
  }finally{await c.close().catch(()=>{});}
}
if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url){main(process.argv.slice(2)).catch(e=>{console.error('Event operation failed:',e.message);process.exitCode=1;});}
