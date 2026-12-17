import {readFileSync} from 'node:fs';
export const CONTRACT=JSON.parse(readFileSync(new URL('./events-topology.json',import.meta.url),'utf8'));
export const SPEC=CONTRACT.consumers['notification-service'];
export function retryCount(headers,exchange,domainExchange){
  if(exchange===domainExchange)return 0;
  const n=headers['x-event-retry-count']??headers[SPEC.retryHeader];
  return Number.isSafeInteger(n)?Math.min(CONTRACT.maxRetries,Math.max(0,n)):0;
}
