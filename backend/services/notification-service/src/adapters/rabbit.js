import amqp from 'amqplib';
import {setTimeout as sleep} from 'node:timers/promises';
import {decode,KINDS} from './codec.js';
import {Failure,uid} from '../core/model.js';
import {CONTRACT,SPEC,retryCount} from './topology.js';
export const QUEUE=SPEC.queue,DELIVERY=SPEC.deliveryExchange,FAILED=SPEC.failedQueue;
export async function pause(ms,signal){try{await sleep(ms,undefined,{signal});}catch(e){if(e.name!=='AbortError')throw e;}}
export async function deadline(work,ms=5000){let timer;try{return await Promise.race([work,new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error('AMQP confirm timeout')),ms);})]);}finally{clearTimeout(timer);}}
export class Broker {
  constructor(settings){this.settings=settings;}
  async connect(){const c=await amqp.connect(this.settings.broker,{timeout:3000});c.on('error',()=>console.warn('Notification broker connection lost'));return c;}
  async channel(c){const ch=await c.createConfirmChannel();ch.on('error',()=>console.warn('Notification broker channel lost'));return ch;}
  async confirmed(ch,exchange,key,body,properties={}){
    let returned=false;const handler=()=>{returned=true;};ch.on('return',handler);
    try{
      await deadline(new Promise((resolve,reject)=>ch.publish(exchange,key,body,{...properties,persistent:true,mandatory:true,contentType:'application/json',contentEncoding:'UTF-8'},error=>error?reject(error):resolve())));
      if(returned)throw new Error('AMQP delivery has no route');
    }finally{ch.off('return',handler);}
  }
  async topology(ch){
    await ch.assertExchange(this.settings.exchange,'topic',{durable:true});
    await ch.assertExchange(DELIVERY,'direct',{durable:true});await ch.assertExchange(FAILED,'direct',{durable:true});
    await ch.assertQueue(QUEUE,{durable:true});await ch.bindQueue(QUEUE,DELIVERY,'work');
    for(const kind of KINDS)await ch.bindQueue(QUEUE,this.settings.exchange,kind);
    await ch.assertQueue(FAILED,{durable:true});await ch.bindQueue(FAILED,FAILED,'failed');
    for(const [i,ttl] of CONTRACT.retryDelaysMs.entries()){
      const q=`${QUEUE}.retry.${i+1}`;
      await ch.assertQueue(q,{durable:true,arguments:{'x-message-ttl':ttl,'x-dead-letter-exchange':DELIVERY,'x-dead-letter-routing-key':'work'}});
      await ch.bindQueue(q,DELIVERY,`retry.${i+1}`);
    }
  }
}
export class Consumer {
  constructor(broker,service){this.broker=broker;this.service=service;}
  async process(ch,msg){
    let id='unparsed',type='unparsed';try{id=uid(msg.properties.messageId);}catch{}
    const headers={...msg.properties.headers},publicDelivery=msg.fields.exchange===this.broker.settings.exchange;
    const originalExchange=publicDelivery?msg.fields.exchange:headers['x-event-original-exchange']??this.broker.settings.exchange;
    const originalKey=publicDelivery?msg.fields.routingKey:headers['x-event-original-routing-key']??msg.properties.type;
    try{
      const event=decode(msg.content);id=event.eventId;type=event.eventType;
      if(![this.broker.settings.exchange,DELIVERY].includes(msg.fields.exchange))throw new Failure(400,'Exchange incompatible');
      if((publicDelivery&&msg.fields.routingKey!==type)||(!publicDelivery&&originalKey&&originalKey!==type))throw new Failure(400,'Clave de enrutamiento incompatible');
      if(msg.properties.messageId!==undefined&&msg.properties.messageId!==id)throw new Failure(400,'messageId no coincide con eventId');
      if(msg.properties.type!==undefined&&msg.properties.type!==type)throw new Failure(400,'Tipo AMQP incompatible');
      if(msg.properties.contentType&&msg.properties.contentType.split(';')[0].trim().toLowerCase()!=='application/json')throw new Failure(400,'Contenido AMQP incompatible');
      if(msg.properties.contentEncoding&&msg.properties.contentEncoding.toLowerCase().replaceAll('-','')!=='utf8')throw new Failure(400,'Codificación AMQP incompatible');
      await this.service.consume(event);
    }catch(error){
      const count=retryCount(headers,msg.fields.exchange,this.broker.settings.exchange);
      const permanent=error instanceof Failure&&error.status<500,exhausted=count>=CONTRACT.maxRetries;
      const category=permanent?'permanent':exhausted?'exhausted':'retry';
      const exchange=permanent||exhausted?FAILED:DELIVERY,key=permanent||exhausted?'failed':`retry.${count+1}`;
      const at=new Date().toISOString(),reason=error instanceof Failure?error.message:(error.code??error.name);
      Object.assign(headers,{'x-event-consumer':'notification-service','x-event-id':id,'x-event-type':type,
        'x-event-retry-count':count+1,'x-event-original-exchange':originalExchange,'x-event-original-routing-key':originalKey??type,
        'x-event-failure-category':category,'x-event-failure-reason':reason,'x-event-last-failed-at':at,
        [SPEC.retryHeader]:count+1,[SPEC.failureHeader]:reason});
      headers['x-event-first-failed-at']??=at;
      await this.broker.confirmed(ch,exchange,key,msg.content,{messageId:msg.properties.messageId,type:msg.properties.type,headers});
      console.warn('Notification event',id,'category='+category,'retries='+(count+1),'reason='+(error.code??error.name));
    }
    ch.ack(msg);
  }
  async run(signal){
    while(!signal.aborted){
      let conn;
      try{
        conn=await this.broker.connect();const ch=await this.broker.channel(conn);await this.broker.topology(ch);
        while(!signal.aborted){
          for(let i=0;i<20&&!signal.aborted;i++){const msg=await ch.get(QUEUE,{noAck:false});if(!msg)break;await this.process(ch,msg);}
          await pause(500,signal);
        }
      }catch(e){if(!signal.aborted)console.warn('Notification consumer deferred:',e.code??e.name);}
      finally{if(conn)await conn.close().catch(()=>{});}
      if(!signal.aborted)await pause(1000,signal);
    }
  }
}
