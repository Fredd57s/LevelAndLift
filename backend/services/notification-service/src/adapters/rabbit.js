import amqp from 'amqplib';
import {setTimeout as sleep} from 'node:timers/promises';
import {decode,KINDS} from './codec.js';
import {Failure,uid} from '../core/model.js';
export const QUEUE='notification-service.events',DELIVERY='notification-service.delivery',FAILED='notification-service.failed';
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
    for(const [i,ttl] of [1000,5000,15000].entries()){
      const q=`${QUEUE}.retry.${i+1}`;
      await ch.assertQueue(q,{durable:true,arguments:{'x-message-ttl':ttl,'x-dead-letter-exchange':DELIVERY,'x-dead-letter-routing-key':'work'}});
      await ch.bindQueue(q,DELIVERY,`retry.${i+1}`);
    }
  }
}
export class Consumer {
  constructor(broker,service){this.broker=broker;this.service=service;}
  async process(ch,msg){
    let id='unparsed';try{id=uid(msg.properties.messageId);}catch{}
    try{
      const event=decode(msg.content);id=event.eventId;
      if(msg.fields.exchange!==DELIVERY && msg.fields.routingKey!==event.eventType)throw new Failure(400,'Clave de enrutamiento incompatible');
      await this.service.consume(event);
    }catch(error){
      const headers={...msg.properties.headers};let count=headers['notification-retry-count'];
      count=Number.isSafeInteger(count)?Math.min(3,Math.max(0,count)):0;
      const permanent=error instanceof Failure && error.status<500;
      const failed=permanent||count>=3,exchange=failed?FAILED:DELIVERY,key=failed?'failed':`retry.${count+1}`;
      headers['notification-retry-count']=count+1;
      headers['notification-failure']=error instanceof Failure?error.message:(error.code??error.name);
      await this.broker.confirmed(ch,exchange,key,msg.content,{messageId:msg.properties.messageId,type:msg.properties.type,headers});
      console.warn('Notification event',id,'routed to',key,error.code??error.name);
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
