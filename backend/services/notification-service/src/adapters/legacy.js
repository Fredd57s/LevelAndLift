import pg from 'pg';
import {randomUUID} from 'node:crypto';
import {ensureUser,Repository} from './postgres.js';
import {uid,text,instant,session,Failure} from '../core/model.js';
import {Notifications} from '../core/service.js';
export async function importLegacy(store,url,cutoffValue){
  const cutoff=instant(cutoffValue),source=new pg.Client({connectionString:url,connectionTimeoutMillis:3000});
  await source.connect();
  const service=new Notifications({store,training:{session:async()=>{throw new Error('Not used during import');}},clock:{now:()=>new Date()}});
  try{
    await source.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    return await store.transaction(async target=>{
      const owners=(await source.query('SELECT id FROM players ORDER BY id')).rows;
      for(const owner of owners){
        const id=uid(owner.id);await ensureUser(target,id);
        const row=(await target.query('SELECT legacy_cutoff FROM notification_users WHERE user_id=$1 FOR UPDATE',[id])).rows[0];
        if(row.legacy_cutoff && row.legacy_cutoff.getTime()!==cutoff.getTime())throw new Failure(409,'Importación con otro corte');
        if(!row.legacy_cutoff){
          const written=(await target.query('SELECT EXISTS(SELECT 1 FROM notification_effects WHERE owner_id=$1) AS used',[id])).rows[0].used;
          if(written)throw new Failure(409,'El destino ya procesa eventos para ese usuario');
          await target.query('UPDATE notification_users SET legacy_cutoff=$2 WHERE user_id=$1',[id,cutoff]);
        }
      }
      const ownerIds=new Set(owners.map(x=>x.id));
      const messages=(await source.query('SELECT id,owner_id,message,created_at::text AS created_at_text,"read" AS is_read FROM inbox_messages ORDER BY id')).rows;
      for(const m of messages){
        uid(m.owner_id);text(m.id,255);text(m.message,4000);
        if(!ownerIds.has(m.owner_id)||typeof m.is_read!=='boolean')throw new Failure(409,'Aviso histórico sin jugador o estado válido');
        const old=(await target.query('SELECT id FROM notification_messages WHERE id=$1',[m.id])).rows[0];
        if(old){
          const identical=(await target.query(`SELECT id FROM notification_messages WHERE id=$1 AND owner_id=$2 AND message=$3
            AND created_at IS NOT DISTINCT FROM $4::TIMESTAMPTZ AND is_read=$5 AND type='LEGACY'`,[m.id,m.owner_id,m.message,m.created_at_text,m.is_read])).rowCount;
          if(!identical)throw new Failure(409,'Aviso importado con cambios');
        }else await target.query(`INSERT INTO notification_messages(id,owner_id,type,message,created_at,is_read,dedupe_key)
          VALUES($1,$2,'LEGACY',$3,$4,$5,$6)`,[m.id,m.owner_id,m.message,m.created_at_text,m.is_read,'legacy:'+m.id]);
      }
      const sessions=(await source.query('SELECT id,owner_id,name,status,scheduled_date FROM routine_quests ORDER BY id')).rows;
      for(const row of sessions){
        if(!ownerIds.has(row.owner_id))throw new Failure(409,'Sesión histórica sin jugador');
        const repo=new Repository(target,row.owner_id),snapshot=session({questId:row.id,revision:0,title:row.name,status:row.status??'PENDING',scheduledDate:row.scheduled_date},row.owner_id);
        const old=await repo.session(row.id);
        if(old && JSON.stringify(old)!==JSON.stringify(snapshot)){
          // JSONB orders object keys; compare fields, never serialized key insertion order.
          if(Object.keys(snapshot).some(k=>old[k]!==snapshot[k]))throw new Failure(409,'Proyección importada con cambios');
        }
        if(!old)await repo.saveSession(snapshot);
        await service.sync(repo,snapshot);
      }
      await target.query('INSERT INTO notification_import_runs(id,cutoff,users_count,messages_count,sessions_count) VALUES($1,$2,$3,$4,$5)',[randomUUID(),cutoff,owners.length,messages.length,sessions.length]);
      return {users:owners.length,messages:messages.length,sessions:sessions.length};
    });
  }finally{await source.query('ROLLBACK').catch(()=>{});await source.end();}
}
