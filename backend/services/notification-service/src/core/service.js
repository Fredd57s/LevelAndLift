import {Failure,uid,integer,text,date,instant,canonical,digest,stable,preferences,ACTIVE,localDay,dueAt,session} from './model.js';
import {requirePorts} from '../ports/contracts.js';

export class Notifications {
  constructor(ports) { requirePorts(ports); Object.assign(this,ports); }
  async list(user) { return this.store.withUser(uid(user),r=>r.messages()); }
  async unread(user) { return this.store.withUser(uid(user),async r=>({unreadCount:await r.unread()})); }
  async markRead(user,id) {
    text(id,255);
    return this.store.withUser(uid(user),async r=>{if(!await r.read(id,this.clock.now())) throw new Failure(404,'Notificación no encontrada');});
  }
  async getPreferences(user) { return this.store.withUser(uid(user),r=>r.preferences()); }
  async setPreferences(user,value) {
    value=preferences(value);
    return this.store.withUser(uid(user),async r=>{
      const prior=await r.preferences();
      if(canonical(prior)!==canonical(value)) {
        await r.setPreferences(value); await r.cancelJobs();
        for(const s of await r.sessions()) await this.sync(r,s,value);
      }
      return value;
    });
  }
  async sync(repo,s,prefs=null) {
    await repo.cancelJobs(s.questId);
    prefs=prefs ?? await repo.preferences();
    if(prefs.remindersEnabled && ACTIVE.has(s.status) && s.scheduledDate && s.scheduledDate>=localDay(this.clock.now())) {
      await repo.upsertJob({id:stable(`job:${s.questId}:${s.scheduledDate}`),questId:s.questId,scheduledDate:s.scheduledDate,
        revision:s.revision,dueAt:dueAt(s.scheduledDate,prefs.reminderTime)});
    }
  }
  async project(repo,user,data,{canonicalSnapshot=false}={}) {
    if(!data || typeof data!=="object" || Array.isArray(data))throw new Failure(400,"Sesión inválida");
    const old=await repo.session(uid(data.questId));
    if(old && old.userId!==user) throw new Failure(409,'Misión de otro usuario');
    const revision=integer(data.revision,canonicalSnapshot?0:1);
    if(old && revision<old.revision) return old;
    let next;
    if(!canonicalSnapshot && revision>(old?.revision ?? 0)+1) {
      next=await this.training.session(user,data.questId);
      if(next.revision<revision || next.questId!==data.questId || next.userId!==user) throw new Failure(503,'Instantánea de sesión incompleta');
    } else next=session(data,user,old);
    if(old && next.revision===old.revision) {
      if(canonical(old)!==canonical(next)) throw new Failure(409,'Revisión reutilizada con otro contenido');
      return old;
    }
    if(old?.status==='COMPLETED' && next.status!=='COMPLETED') throw new Failure(409,'No se puede reabrir una misión completada');
    await repo.saveSession(next); await this.sync(repo,next);
    return next;
  }
  async alert(repo,user,key,type,message,data,pref,event) {
    const signature=digest(data);
    const first=await repo.effect(key,signature);
    if(!first) return;
    const settings=await repo.preferences();
    const cutoff=await repo.cutoff();
    // Migration suppresses historical event replays: legacy text cannot be mapped to missing quest IDs.
    if(!settings[pref] || (cutoff && event.occurredAt<=cutoff)) return;
    await repo.addMessage({id:stable(`${user}:${key}`),type,message,createdAt:event.occurredAt,
      questId:data.questId ?? null,dedupeKey:key});
  }
  async consume(event) {
    return this.store.withUser(uid(event.userId),async r=>{
      const previous=await r.inbox(event.eventId);
      if(previous) {if(previous!==event.fingerprint) throw new Failure(409,'eventId reutilizado');return;}
      const d=event.data, user=event.userId, kind=event.eventType;
      if(kind.startsWith('training.')) {
        if(kind==='training.paused' || kind==='training.resumed') {
          for(const item of d.sessions) await this.project(r,user,item);
        } else {
          const s=await this.project(r,user,{...d,...(kind==='training.completed'?{status:'COMPLETED'}:kind==='training.cancelled'?{status:'CANCELLED'}:{})});
          if(kind==='training.completed' && s.status==='COMPLETED') await this.alert(r,user,`mission:${s.questId}`,'MISSION',`¡Misión «${s.title}» completada!`,{questId:s.questId},'missionAlerts',event);
        }
      } else if(kind==='player.level-up') {
        const level=integer(d.level,2,1000000),questId=uid(d.questId);
        await this.alert(r,user,`level:${level}`,'LEVEL',`¡Subiste al nivel ${level}!`,{level,questId},'levelAlerts',event);
      } else if(kind==='player.record') {
        const exercise=text(d.exercise,200).toLowerCase(),questId=uid(d.questId);
        await this.alert(r,user,`record:${questId}:${exercise}`,'RECORD',`¡Nuevo récord en ${exercise}!`,{questId,exercise},'recordAlerts',event);
      } else if(kind==='progress.stagnated') {
        const exercise=text(d.exercise,200).toLowerCase(),weekStart=date(d.weekStart);
        if(new Date(weekStart+'T12:00:00Z').getUTCDay()!==1) throw new Failure(400,'weekStart debe ser lunes');
        await this.alert(r,user,`stagnation:${exercise}:${weekStart}`,'STAGNATION',`Tu progreso en ${exercise} se ha estancado. Revisa tu entrenamiento.`,{exercise,weekStart},'stagnationAlerts',event);
      } else throw new Failure(400,'Tipo de evento incompatible');
      await r.markInbox(event);
    });
  }
  async deliver(user,jobId) {
    return this.store.withUser(uid(user),async r=>{
      const job=await r.job(jobId);
      if(!job || job.status!=='PENDING') return 'ignored';
      const now=this.clock.now(),today=localDay(now),prefs=await r.preferences();
      if(job.scheduledDate<today) {await r.finishJob(job.id,'EXPIRED');return 'expired';}
      if(!prefs.remindersEnabled) {await r.finishJob(job.id,'CANCELLED');return 'cancelled';}
      if(job.scheduledDate>today || job.dueAt>now) return 'waiting';
      let s;
      try {
        const canonical=await this.training.session(user,job.questId);
        const old=await r.session(job.questId);
        if(canonical.userId!==user || canonical.questId!==job.questId || canonical.revision<(old?.revision ?? 0)) throw new Failure(503,'Instantánea atrasada');
        s=await this.project(r,user,canonical,{canonicalSnapshot:true});
      } catch(error) {
        if(error instanceof Failure && error.status>=500) {await r.retryJob(job.id,now);return 'deferred';}
        throw error;
      }
      if(!ACTIVE.has(s.status) || s.scheduledDate!==today) {await r.finishJob(job.id,'CANCELLED');return 'cancelled';}
      // Sync may have changed the due time while reconciling; honor the current preferences.
      if(dueAt(today,prefs.reminderTime)>now) return 'waiting';
      const key=`reminder:${s.questId}:${today}`;
      await r.addMessage({id:stable(`${user}:${key}`),type:'REMINDER',message:`Hoy tienes programada la misión «${s.title}».`,createdAt:now,questId:s.questId,dedupeKey:key});
      await r.finishJob(job.id,'SENT');return 'sent';
    });
  }
}
