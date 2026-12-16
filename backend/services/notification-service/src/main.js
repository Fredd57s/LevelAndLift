import {settings} from './adapters/config.js';
import {Store} from './adapters/postgres.js';
import {Remote} from './adapters/remote.js';
import {app} from './adapters/http.js';
import {Workers} from './adapters/workers.js';
import {Notifications} from './core/service.js';
const config=settings(),store=new Store(config.databaseUrl),remote=new Remote(config),clock={now:()=>new Date()};
const service=new Notifications({store,training:remote,clock});
await store.health();
const workers=new Workers(config,store,service,clock);
const server=app({service,identity:remote,store}).listen(config.port,'0.0.0.0',()=>{workers.start();console.info('Notification service listening on port',server.address().port);});
let stopping=false;
async function stop(){if(stopping)return;stopping=true;try{const closed=new Promise((resolve,reject)=>server.close(e=>e?reject(e):resolve()));await workers.close();await closed;await store.close();}catch{process.exitCode=1;}}
process.on('SIGTERM',stop);process.on('SIGINT',stop);
