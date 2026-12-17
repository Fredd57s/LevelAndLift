import {randomUUID} from 'node:crypto';
import {Notifications} from '../src/core/service.js';
import {DEFAULTS,Failure,session} from '../src/core/model.js';
import {decode} from '../src/adapters/codec.js';
export const USER='550e8400-e29b-41d4-a716-446655440000';
export const OTHER='550e8400-e29b-41d4-a716-446655440001';
export const NOW=new Date('2026-12-16T17:00:00Z');
export function scheduled(overrides={}){return {questId:randomUUID(),revision:1,status:'PENDING',scheduledDate:'2026-12-16',title:'Piernas',...overrides};}
export function envelope(kind,data={},user=USER,overrides={}){return {eventId:randomUUID(),eventType:kind,version:1,source:kind.startsWith('training.')?'training-service':kind.startsWith('player.')?'gamification-service':'progress-service',occurredAt:NOW.toISOString(),data:{userId:user,...data},...overrides};}
export function event(kind,data={},user=USER,overrides={}){return decode(Buffer.from(JSON.stringify(envelope(kind,data,user,overrides))));}
export class Memory {
  constructor(){this.db={users:new Map(),messages:new Map(),sessions:new Map(),inbox:new Map(),effects:new Map(),jobs:new Map()};}
  async withUser(user,fn){const before=structuredClone(this.db);if(!this.db.users.has(user))this.db.users.set(user,{preferences:{...DEFAULTS},cutoff:null});try{return await fn(new Repo(this,user));}catch(e){this.db=before;throw e;}}
}
class Repo {
  constructor(store,user){this.store=store;this.user=user;}
  get db(){return this.store.db;}
  async inbox(id){return this.db.inbox.get(id);}
  async markInbox(e){this.db.inbox.set(e.eventId,e.fingerprint);}
  async preferences(){return this.db.users.get(this.user).preferences;}
  async setPreferences(p){this.db.users.get(this.user).preferences=p;}
  async cutoff(){return this.db.users.get(this.user).cutoff;}
  async effect(key,hash){const k=this.user+':'+key,old=this.db.effects.get(k);if(old){if(old!==hash)throw new Failure(409,'Conflict');return false;}this.db.effects.set(k,hash);return true;}
  async addMessage(m){if(![...this.db.messages.values()].some(x=>x.ownerId===this.user&&x.dedupeKey===m.dedupeKey))this.db.messages.set(m.id,{...m,ownerId:this.user,read:false,readAt:null});}
  async messages(){return [...this.db.messages.values()].filter(m=>m.ownerId===this.user).sort((a,b)=>b.createdAt-a.createdAt||b.id.localeCompare(a.id)).slice(0,100);}
  async unread(){return [...this.db.messages.values()].filter(m=>m.ownerId===this.user&&!m.read).length;}
  async read(id,now){const m=this.db.messages.get(id);if(!m||m.ownerId!==this.user)return false;m.read=true;m.readAt??=now;return true;}
  async session(q){return this.db.sessions.get(q)??null;}
  async sessions(){return [...this.db.sessions.values()].filter(s=>s.userId===this.user);}
  async saveSession(s){this.db.sessions.set(s.questId,s);}
  async cancelJobs(q=null){for(const j of this.db.jobs.values())if(j.userId===this.user&&j.status==='PENDING'&&(!q||j.questId===q))j.status='CANCELLED';}
  async upsertJob(j){if(this.db.jobs.get(j.id)?.status==='SENT')return;this.db.jobs.set(j.id,{...j,userId:this.user,status:'PENDING',attempts:0});}
  async job(id){const j=this.db.jobs.get(id);return j?.userId===this.user?j:null;}
  async finishJob(id,status){this.db.jobs.get(id).status=status;}
  async retryJob(id){this.db.jobs.get(id).attempts++;}
}
export function world(){
  const store=new Memory(),snapshots=new Map();let now=NOW;
  const training={session:async(user,id)=>{const value=snapshots.get(id);if(!value)throw new Failure(503,'Missing snapshot');return value;}};
  const service=new Notifications({store,training,clock:{now:()=>new Date(now)}});
  return {store,snapshots,service,setNow:value=>{now=new Date(value);},snapshot:p=>snapshots.set(p.questId,session(p,p.userId??USER)),jobs:()=>[...store.db.jobs.values()],messages:()=>[...store.db.messages.values()]};
}
