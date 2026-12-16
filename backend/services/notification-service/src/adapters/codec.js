import {Failure,uid,instant,digest,integer} from '../core/model.js';
export const KINDS=['training.scheduled','training.rescheduled','training.cancelled','training.completed','training.paused','training.resumed','player.level-up','player.record','progress.stagnated'];
export function decode(body){
  try{
    if(body.length>1048576)throw new Error();
    const e=JSON.parse(body.toString('utf8'));
    if(!KINDS.includes(e.eventType)||e.version!==1||!e.data||typeof e.data!=='object'||Array.isArray(e.data))throw new Error();
    const expected=e.eventType.startsWith('training.')?'training-service':e.eventType.startsWith('player.')?'gamification-service':'progress-service';
    if(e.source!==expected)throw new Error();
    if(['training.paused','training.resumed'].includes(e.eventType)){
      uid(e.data.pauseId);
      if(!Array.isArray(e.data.sessions)||e.data.sessions.length>10000)throw new Error();
    }
    return {eventId:uid(e.eventId),eventType:e.eventType,occurredAt:instant(e.occurredAt),userId:uid(e.data.userId),data:e.data,fingerprint:digest(e)};
  }catch{throw new Failure(400,'Evento incompatible con el contrato v1');}
}
