/**
 * Application ports (structural interfaces; no Express/pg/AMQP dependency).
 * @typedef {{now: () => Date}} Clock
 * @typedef {{validate: (authorization:string) => Promise<string>}} Identity
 * @typedef {{session: (userId:string,questId:string) => Promise<object>}} Training
 * @typedef {{withUser: (userId:string,work:(repository:Repository)=>Promise<any>) => Promise<any>}} UnitOfWork
 * @typedef {object} Repository
 * @property {(id:string)=>Promise<string|undefined>} inbox
 * @property {(event:object)=>Promise<void>} markInbox
 * @property {()=>Promise<object>} preferences
 * @property {(preferences:object)=>Promise<void>} setPreferences
 * @property {()=>Promise<Date|null>} cutoff
 * @property {(key:string,fingerprint:string)=>Promise<boolean>} effect
 * @property {(message:object)=>Promise<void>} addMessage
 * @property {()=>Promise<object[]>} messages
 * @property {()=>Promise<number>} unread
 * @property {(id:string,now:Date)=>Promise<boolean>} read
 * @property {(questId:string)=>Promise<object|null>} session
 * @property {()=>Promise<object[]>} sessions
 * @property {(session:object)=>Promise<void>} saveSession
 * @property {(questId?:string)=>Promise<void>} cancelJobs
 * @property {(job:object)=>Promise<void>} upsertJob
 * @property {(id:string)=>Promise<object|null>} job
 * @property {(id:string,status:string)=>Promise<void>} finishJob
 * @property {(id:string,now:Date)=>Promise<void>} retryJob
 *
 * Inbound use cases are Notifications.list/unread/markRead/getPreferences/
 * setPreferences/consume/deliver. Delivery is an atomic insertion in the owner's inbox.
 */
export function requirePorts({store,training,clock}) {
  if (typeof store?.withUser !== 'function' || typeof training?.session !== 'function' || typeof clock?.now !== 'function') throw new TypeError('Missing notification port');
}
