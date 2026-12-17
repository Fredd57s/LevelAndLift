import { createHash } from 'node:crypto';

export class Failure extends Error {
  constructor(status, message) { super(message); this.name = 'Failure'; this.status = status; }
}
export function uid(value) {
  if (typeof value !== 'string' || !/^[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}$/i.test(value)) throw new Failure(400, 'Identificador UUID inválido');
  return value;
}
export function date(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value) || Number(value.slice(0,4)) < 1) throw new Failure(400, 'Fecha local inválida');
  const d = new Date(value + 'T00:00:00Z');
  if (!Number.isFinite(d.getTime()) || d.toISOString().slice(0,10) !== value) throw new Failure(400, 'Fecha local inválida');
  return value;
}
export function instant(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,9})?(?:Z|[+-]\d{2}:\d{2})$/.test(value)) throw new Failure(400, 'Instante con zona requerido');
  const parsed = new Date(value);
  if (!Number.isFinite(parsed.getTime())) throw new Failure(400, 'Instante inválido');
  date(value.slice(0,10));
  return parsed;
}
export function text(value, max=500) {
  if (typeof value !== 'string' || !value.trim() || value.length > max) throw new Failure(400, 'Texto inválido');
  return value.trim();
}
export function integer(value, min=0, max=2147483647) {
  if (!Number.isSafeInteger(value) || value < min || value > max) throw new Failure(400, 'Entero fuera de rango');
  return value;
}
export function canonical(value) {
  if (value === null || typeof value !== 'object') return JSON.stringify(value);
  if (Array.isArray(value)) return '[' + value.map(canonical).join(',') + ']';
  return '{' + Object.keys(value).sort().map(k => JSON.stringify(k)+':'+canonical(value[k])).join(',') + '}';
}
export function digest(value) { return createHash('sha256').update(canonical(value)).digest('hex'); }
export function stable(key) {
  const h=createHash('sha256').update('levelandlift.notification:'+key).digest('hex');
  return `${h.slice(0,8)}-${h.slice(8,12)}-8${h.slice(13,16)}-a${h.slice(17,20)}-${h.slice(20,32)}`;
}
export const ZONE='America/Guayaquil';
const dayFormatter=new Intl.DateTimeFormat('en-US',{timeZone:ZONE,year:'numeric',month:'2-digit',day:'2-digit'});
export function localDay(now) {
  const p=Object.fromEntries(dayFormatter.formatToParts(now).map(x=>[x.type,x.value]));
  return `${p.year}-${p.month}-${p.day}`;
}
export const DEFAULTS=Object.freeze({missionAlerts:true,recordAlerts:true,levelAlerts:true,stagnationAlerts:true,remindersEnabled:true,reminderTime:'08:00',timeZone:ZONE});
export function preferences(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).some(k=>!Object.hasOwn(DEFAULTS,k))) throw new Failure(400,'Preferencias inválidas');
  for (const k of ['missionAlerts','recordAlerts','levelAlerts','stagnationAlerts','remindersEnabled']) if (typeof value[k] !== 'boolean') throw new Failure(400,'Preferencias incompletas');
  if (typeof value.reminderTime !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(value.reminderTime) || (value.timeZone !== undefined && value.timeZone !== ZONE)) throw new Failure(400,'Hora o zona inválida');
  return {...value,timeZone:ZONE};
}
export function dueAt(day, time) { return new Date(date(day)+'T'+time+':00-05:00'); }
export const ACTIVE=new Set(['PENDING','IN_PROGRESS','PARTIAL']);
export const STATES=new Set([...ACTIVE,'FAILED','COMPLETED','PAUSED','CANCELLED']);
export function session(data, user, previous=null) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Failure(400,'Sesión inválida');
  if (data.userId !== undefined && data.userId !== user) throw new Failure(409,'Sesión de otro usuario');
  const value={questId:uid(data.questId),userId:uid(user),revision:integer(data.revision),
    scheduledDate:Object.hasOwn(data,'scheduledDate') ? data.scheduledDate : previous?.scheduledDate ?? null,
    status:data.status ?? previous?.status,title:data.title === undefined ? previous?.title ?? 'Rutina' : text(data.title)};
  if (!STATES.has(value.status)) throw new Failure(400,'Estado inválido');
  if (value.scheduledDate !== null) date(value.scheduledDate);
  else if (value.revision > 0) throw new Failure(400,'Los eventos nuevos requieren fecha');
  return value;
}
