import {Broker,Consumer,pause} from './rabbit.js';
export class Workers {
  constructor(settings,store,service,clock){Object.assign(this,{settings,store,service,clock});this.abort=new AbortController();this.tasks=[];}
  start(){
    const signal=this.abort.signal;
    if(this.settings.messaging)this.tasks.push(new Consumer(new Broker(this.settings),this.service).run(signal));
    if(this.settings.reminders)this.tasks.push(this.reminders(signal));
  }
  async reminders(signal){
    while(!signal.aborted){
      try{
        for(const job of await this.store.due(this.clock.now())){
          if(signal.aborted)break;
          try{await this.service.deliver(job.userId,job.id);}catch(e){console.warn('Reminder',job.id,'deferred:',e.code??e.name);}
        }
      }catch(e){if(!signal.aborted)console.warn('Reminder cycle deferred:',e.code??e.name);}
      await pause(1000,signal);
    }
  }
  async close(){this.abort.abort();await Promise.all(this.tasks);}
}
