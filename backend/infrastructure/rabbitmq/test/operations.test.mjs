import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile,mkdtemp,stat} from 'node:fs/promises';
import {manifest,copies,spec,replayEnvelope,metadata,replay} from '../events.mjs';
const vectors=JSON.parse(await readFile(new URL('../contract-vectors.json',import.meta.url),'utf8')).vectors;
const body=v=>v.oversized?Buffer.alloc(manifest.maxBodyBytes+1):v.hex?Buffer.from(v.hex,'hex'):Buffer.from(v.body);
test('runtime contracts and vectors are synchronized',async()=>assert.equal((await copies()).copies,3));
test('three consumers have independent durable destinations and bounded retry paths',()=>{
  assert.equal(manifest.maxRetries,manifest.retryDelaysMs.length);assert.equal(new Set(Object.values(manifest.consumers).map(c=>c.queue)).size,3);
  for(const c of Object.values(manifest.consumers)){assert.ok(c.bindings.includes('training.completed'));assert.ok(c.queue!==c.failedQueue);}
});
for(const v of vectors)test('operations envelope: '+v.name,()=>{if(v.valid)assert.equal(replayEnvelope(body(v),'notification-service').eventType,'training.completed');else assert.throws(()=>replayEnvelope(body(v),'notification-service'));});
test('inspection only shows metadata and a digest, not payload text',()=>{
  const r=metadata({properties:{messageId:'a5ec3e26-10ab-40cd-a304-197632661742',headers:{'x-event-consumer':'progress-service','x-event-failure-category':'permanent','x-event-failure-reason':'invalid version'}},content:Buffer.from('private-body')});
  assert.equal(r.category,'permanent');assert.equal(r.sha256.length,64);assert.ok(!JSON.stringify(r).includes('private-body'));
});
test('wrong requested replay identity requeues the head without publishing',async()=>{
  let requeued=0,published=0;const m={content:body(vectors[0]),properties:{headers:{}}};
  const ch={get:async()=>m,nack:()=>requeued++,close:async()=>{},on:()=>{},off:()=>{},publish:()=>published++};
  await assert.rejects(replay(ch,'notification-service','550e8400-e29b-41d4-a716-446655440000'));
  assert.equal(requeued,1);assert.equal(published,0);
});

test('inspection separates the validated event ID from contradictory transport metadata',()=>{
  const eventId='a5ec3e26-10ab-40cd-a304-197632661742',transport='550e8400-e29b-41d4-a716-446655440000';
  const r=metadata({properties:{messageId:transport,headers:{'x-event-id':eventId}},content:Buffer.from('{}')});
  assert.equal(r.eventId,eventId);assert.equal(r.transportMessageId,transport);
});
