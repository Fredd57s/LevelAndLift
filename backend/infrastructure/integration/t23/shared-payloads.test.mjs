import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile,writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {decode} from '../../../services/notification-service/src/adapters/codec.js';
import {session} from '../../../services/notification-service/src/core/model.js';

const fixture=JSON.parse(await readFile(new URL('./fixtures/mission-events.json',import.meta.url),'utf8'));
test('#23 Node preserves the common mission facts and rejects incompatible envelopes',async()=>{
  assert.equal(fixture.vectors.length,5);const results=[];
  for(const vector of fixture.vectors){
    const bytes=Buffer.from(JSON.stringify(vector.event));
    if(!vector.valid){assert.throws(()=>decode(bytes));results.push({name:vector.name,valid:false});continue;}
    const e=decode(bytes),d=e.data,projected=session(d,e.userId);
    const facts={eventId:e.eventId,eventType:e.eventType,userId:e.userId,questId:projected.questId,revision:projected.revision,
      scheduledDate:projected.scheduledDate,completedEpochMs:new Date(d.completedAt).getTime(),baseXp:d.baseXp,completionRate:d.completionRate,
      exercises:d.exercises.map(({name,sets,reps,weightKg})=>({name,sets,reps,weightKg}))};
    assert.deepEqual(facts,vector.expected,vector.name);results.push({name:vector.name,valid:true,facts});
  }
  if(process.env.T23_REPORT_DIR)await writeFile(resolve(process.env.T23_REPORT_DIR,'node.json'),JSON.stringify({runId:process.env.T23_RUN_ID,results},null,2));
});
