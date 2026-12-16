import pg from 'pg';
import {DEFAULTS,Failure,canonical,session} from '../core/model.js';
const {Pool}=pg;
const jobRow=r=>r?{id:r.id,userId:r.owner_id,questId:r.quest_id,scheduledDate:r.scheduled_date,
  revision:Number(r.source_revision),dueAt:r.due_at,status:r.status,attempts:r.attempts}:null;
// A local calendar date must never be converted through the server's process timezone.
pg.types.setTypeParser(1082,value=>value);

export class Store {
  constructor(url) {
    this.pool=new Pool({connectionString:url,max:12,connectionTimeoutMillis:3000,idleTimeoutMillis:10000,
      statement_timeout:10000,lock_timeout:5000});
    this.pool.on('error',()=>console.warn('Notification idle database connection lost'));
  }
  async close(){await this.pool.end();}
  async transaction(work) {
    const client=await this.pool.connect();
    try {await client.query('BEGIN');const value=await work(client);await client.query('COMMIT');return value;}
    catch(error){try{await client.query('ROLLBACK');}catch{}throw error;}
    finally{client.release();}
  }
  async withUser(user,work) {
    return this.transaction(async c=>{await ensureUser(c,user);await c.query('SELECT user_id FROM notification_users WHERE user_id=$1 FOR UPDATE',[user]);return work(new Repository(c,user));});
  }
  async due(now,limit=20) {
    const r=await this.pool.query("SELECT id,owner_id FROM notification_reminders WHERE status='PENDING' AND due_at<=$1 AND next_attempt_at<=$1 ORDER BY due_at,id LIMIT $2",[now,limit]);
    return r.rows.map(r=>({id:r.id,userId:r.owner_id}));
  }
  async health() {
    for(const table of ['notification_users','notification_messages','notification_sessions','notification_inbox','notification_effects','notification_reminders']) await this.pool.query(`SELECT 1 FROM ${table} WHERE FALSE`);
  }
}
export async function ensureUser(client,user) {await client.query('INSERT INTO notification_users(user_id,preferences) VALUES($1,$2) ON CONFLICT DO NOTHING',[user,DEFAULTS]);}
export class Repository {
  constructor(client,user){this.c=client;this.user=user;}
  async inbox(id){return (await this.c.query('SELECT fingerprint FROM notification_inbox WHERE event_id=$1',[id])).rows[0]?.fingerprint;}
  async markInbox(e){await this.c.query('INSERT INTO notification_inbox(event_id,event_type,fingerprint) VALUES($1,$2,$3)',[e.eventId,e.eventType,e.fingerprint]);}
  async preferences(){return (await this.c.query('SELECT preferences FROM notification_users WHERE user_id=$1',[this.user])).rows[0].preferences;}
  async setPreferences(p){await this.c.query('UPDATE notification_users SET preferences=$2 WHERE user_id=$1',[this.user,p]);}
  async cutoff(){return (await this.c.query('SELECT legacy_cutoff FROM notification_users WHERE user_id=$1',[this.user])).rows[0].legacy_cutoff;}
  async effect(key,signature) {
    const old=(await this.c.query('SELECT fingerprint FROM notification_effects WHERE owner_id=$1 AND business_key=$2',[this.user,key])).rows[0];
    if(old){if(old.fingerprint!==signature)throw new Failure(409,'Clave de aviso con contenido contradictorio');return false;}
    await this.c.query('INSERT INTO notification_effects(owner_id,business_key,fingerprint) VALUES($1,$2,$3)',[this.user,key,signature]);return true;
  }
  async addMessage(m){await this.c.query(`INSERT INTO notification_messages(id,owner_id,type,message,created_at,quest_id,dedupe_key)
    VALUES($1,$2,$3,$4,$5,$6,$7) ON CONFLICT(owner_id,dedupe_key) DO NOTHING`,[m.id,this.user,m.type,m.message,m.createdAt,m.questId,m.dedupeKey]);}
  async messages(){return (await this.c.query(`SELECT id,owner_id AS "ownerId",message,created_at AS "createdAt",is_read AS read,
    read_at AS "readAt",type,quest_id AS "questId" FROM notification_messages WHERE owner_id=$1
    ORDER BY created_at DESC NULLS LAST,id DESC LIMIT 100`,[this.user])).rows;}
  async unread(){return Number((await this.c.query('SELECT COUNT(*) AS count FROM notification_messages WHERE owner_id=$1 AND NOT is_read',[this.user])).rows[0].count);}
  async read(id,now){return (await this.c.query('UPDATE notification_messages SET is_read=TRUE,read_at=COALESCE(read_at,$3) WHERE owner_id=$1 AND id=$2',[this.user,id,now])).rowCount>0;}
  async session(id){return (await this.c.query('SELECT snapshot FROM notification_sessions WHERE quest_id=$1',[id])).rows[0]?.snapshot ?? null;}
  async sessions(){return (await this.c.query('SELECT snapshot FROM notification_sessions WHERE owner_id=$1 ORDER BY quest_id',[this.user])).rows.map(r=>r.snapshot);}
  async saveSession(s){
    const r=await this.c.query(`INSERT INTO notification_sessions(quest_id,owner_id,revision,snapshot) VALUES($1,$2,$3,$4)
      ON CONFLICT(quest_id) DO UPDATE SET revision=EXCLUDED.revision,snapshot=EXCLUDED.snapshot WHERE notification_sessions.owner_id=EXCLUDED.owner_id`,[s.questId,this.user,s.revision,s]);
    if(r.rowCount!==1)throw new Failure(409,'Proyección de otro usuario');
  }
  async cancelJobs(quest=null){await this.c.query("UPDATE notification_reminders SET status='CANCELLED' WHERE owner_id=$1 AND status='PENDING' AND ($2::VARCHAR IS NULL OR quest_id=$2)",[this.user,quest]);}
  async upsertJob(j){await this.c.query(`INSERT INTO notification_reminders(id,owner_id,quest_id,scheduled_date,source_revision,due_at,status)
    VALUES($1,$2,$3,$4,$5,$6,'PENDING') ON CONFLICT(quest_id,scheduled_date) DO UPDATE SET source_revision=EXCLUDED.source_revision,
    due_at=EXCLUDED.due_at,status='PENDING',next_attempt_at=CURRENT_TIMESTAMP,attempts=0
    WHERE notification_reminders.status<>'SENT' AND notification_reminders.owner_id=EXCLUDED.owner_id`,[j.id,this.user,j.questId,j.scheduledDate,j.revision,j.dueAt]);}
  async job(id){return jobRow((await this.c.query('SELECT * FROM notification_reminders WHERE owner_id=$1 AND id=$2',[this.user,id])).rows[0]);}
  async finishJob(id,status){await this.c.query('UPDATE notification_reminders SET status=$3 WHERE owner_id=$1 AND id=$2',[this.user,id,status]);}
  async retryJob(id,now){await this.c.query("UPDATE notification_reminders SET attempts=attempts+1,next_attempt_at=$3::TIMESTAMPTZ+make_interval(secs=>LEAST(300,POWER(2,LEAST(attempts+1,9)))::INTEGER) WHERE owner_id=$1 AND id=$2 AND status='PENDING'",[this.user,id,now]);}
}
