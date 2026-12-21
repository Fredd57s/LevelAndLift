import express from 'express';
import {Failure} from '../core/model.js';
export function app({service,identity,store}){
  const api=express();api.disable('x-powered-by');api.use(express.json({limit:'32kb',strict:true}));
  api.get('/health',async(req,res)=>{try{await store.health();}catch{throw new Failure(503,'Notificaciones temporalmente no disponibles');}res.json({status:'UP'});});
  api.use('/api',async(req,res,next)=>{
    const values=[];for(let i=0;i<req.rawHeaders.length;i+=2)if(req.rawHeaders[i].toLowerCase()==='authorization')values.push(req.rawHeaders[i+1]);
    if(values.length!==1)throw new Failure(401,'Sesión requerida o expirada');
    req.owner=await identity.validate(values[0]);next();
  });
  api.get('/api/notifications',async(req,res)=>res.json(await service.list(req.owner)));
  api.get('/api/notifications/unread-count',async(req,res)=>res.json(await service.unread(req.owner)));
  api.get('/api/notifications/preferences',async(req,res)=>res.json(await service.getPreferences(req.owner)));
  api.put('/api/notifications/preferences',async(req,res)=>res.json(await service.setPreferences(req.owner,req.body)));
  api.put('/api/notifications/:id/read',async(req,res)=>{await service.markRead(req.owner,req.params.id);res.status(204).end();});
  api.use((req,res)=>res.status(404).json({message:'Recurso no encontrado'}));
  api.use((error,req,res,next)=>{
    if(error instanceof Failure)return res.status(error.status).json({message:error.message});
    if(['entity.parse.failed','entity.too.large'].includes(error.type))return res.status(400).json({message:'Solicitud JSON inválida'});
    const database=error.code && /^(08|53|57|58|40|ECONN|ETIMEDOUT)/.test(error.code);
    console.warn('Notification request failed:',error.code??error.name);
    res.status(database?503:500).json({message:database?'Notificaciones temporalmente no disponibles':'Error interno de Notificaciones'});
  });
  return api;
}
