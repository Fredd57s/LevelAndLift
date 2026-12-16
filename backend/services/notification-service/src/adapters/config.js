export function flag(env,key,fallback=true){const value=env[key]??String(fallback);if(!['true','false'].includes(value))throw new Error(`${key} must be true or false`);return value==='true';}
export function settings(env=process.env){
  if(!env.NOTIFICATION_DATABASE_URL)throw new Error('Configure NOTIFICATION_DATABASE_URL');
  return {databaseUrl:env.NOTIFICATION_DATABASE_URL,migrationUrl:env.NOTIFICATION_MIGRATION_DATABASE_URL||env.NOTIFICATION_DATABASE_URL,
    authUrl:(env.AUTH_URL||'http://auth-service:8081').replace(/\/$/,''),trainingUrl:(env.TRAINING_URL||'http://training-service:8082').replace(/\/$/,''),
    secret:env.NOTIFICATION_INTERNAL_TOKEN||env.GAMIFICATION_INTERNAL_TOKEN||'',
    port:Number(env.NOTIFICATION_PORT||8086),messaging:flag(env,'NOTIFICATION_MESSAGING_ENABLED'),reminders:flag(env,'NOTIFICATION_REMINDERS_ENABLED'),
    broker:{hostname:env.RABBITMQ_HOST||'localhost',port:Number(env.RABBITMQ_PORT||5672),username:env.RABBITMQ_USER||'',password:env.RABBITMQ_PASSWORD||'',
      vhost:env.RABBITMQ_VHOST||'levelandlift',heartbeat:10},exchange:env.RABBITMQ_EXCHANGE||'levelandlift.events'};
}
