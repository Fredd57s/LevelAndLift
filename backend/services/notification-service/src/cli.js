import {settings} from './adapters/config.js';
import {migrate} from './adapters/migrations.js';
import {importLegacy} from './adapters/legacy.js';
import {Store} from './adapters/postgres.js';
const command=process.argv[2],config=settings();
if(command==='migrate'){await migrate(config.migrationUrl);console.info('Notification migrations verified');}
else if(command==='import-legacy'){
  const source=process.env.LEGACY_DATABASE_URL,cutoff=process.env.NOTIFICATION_IMPORT_CUTOFF;
  if(!source||!cutoff)throw new Error('Configure read-only LEGACY_DATABASE_URL and NOTIFICATION_IMPORT_CUTOFF');
  const store=new Store(config.databaseUrl);
  try{console.info('Notification import committed:',await importLegacy(store,source,cutoff));}finally{await store.close();}
}else throw new Error('Use: node src/cli.js migrate | import-legacy');
