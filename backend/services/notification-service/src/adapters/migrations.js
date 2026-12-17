import pg from 'pg';
import {readFile,readdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
const directory=new URL('../../migrations/',import.meta.url);
export async function migrate(url,{target=Infinity,dir=directory}={}){
  const c=new pg.Client({connectionString:url,connectionTimeoutMillis:3000});await c.connect();
  try{
    await c.query('BEGIN');await c.query('SELECT pg_advisory_xact_lock(160016)');
    await c.query('CREATE TABLE IF NOT EXISTS notification_schema_history(version INTEGER PRIMARY KEY,checksum CHAR(64) NOT NULL,installed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP)');
    const applied=new Map((await c.query('SELECT version,checksum FROM notification_schema_history')).rows.map(r=>[r.version,r.checksum]));
    const paths=(await readdir(dir)).filter(p=>/^V\d{3}__.+\.sql$/.test(p)).sort();
    if([...applied.keys()].some(v=>!paths.some(p=>Number(p.slice(1,4))===v)))throw new Error('Unknown applied migration');
    for(const file of paths){
      const version=Number(file.slice(1,4)),sql=(await readFile(new URL(file,dir),'utf8')).replace(/\r\n/g,'\n');
      const checksum=createHash('sha256').update(sql).digest('hex');
      if(applied.has(version)){if(applied.get(version)!==checksum)throw new Error('Migration checksum changed');}
      else if(version<=target){await c.query(sql);await c.query('INSERT INTO notification_schema_history(version,checksum) VALUES($1,$2)',[version,checksum]);}
    }
    await c.query('COMMIT');
  }catch(e){await c.query('ROLLBACK').catch(()=>{});throw e;}finally{await c.end();}
}
