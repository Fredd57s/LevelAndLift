import {Failure,uid,session} from '../core/model.js';
export class Remote {
  constructor(settings){this.settings=settings;}
  async get(url,headers){
    let result;
    try{result=await fetch(url,{headers,signal:AbortSignal.timeout(3000),redirect:'error'});}
    catch{throw new Failure(503,'Dependencia temporalmente no disponible');}
    if(result.status===401 && headers.Authorization)throw new Failure(401,'Sesión requerida o expirada');
    if(result.status!==200)throw new Failure(503,'Dependencia temporalmente no disponible');
    try{return await result.json();}catch{throw new Failure(503,'Respuesta de dependencia inválida');}
  }
  async validate(bearer){
    if(typeof bearer!=='string'||!/^Bearer [A-Za-z0-9_-]{43}$/.test(bearer))throw new Failure(401,'Sesión requerida o expirada');
    const identity=await this.get(this.settings.authUrl+'/internal/auth/validate',{Authorization:bearer});
    try{if(typeof identity.username!=='string'||!identity.username.trim())throw new Error();return uid(identity.userId);}
    catch{throw new Failure(503,'Respuesta de Autenticación inválida');}
  }
  async session(user,quest){
    uid(user);uid(quest);
    if(!this.settings.secret)throw new Failure(503,'Configure el contrato interno de Entrenamientos');
    const raw=await this.get(this.settings.trainingUrl+`/internal/training/quests/${quest}/projection`,{'X-Service-Token':this.settings.secret});
    try{if(raw.userId!==user||raw.questId!==quest)throw new Error();return session(raw,user);}
    catch{throw new Failure(503,'Instantánea de Entrenamientos inválida');}
  }
}
