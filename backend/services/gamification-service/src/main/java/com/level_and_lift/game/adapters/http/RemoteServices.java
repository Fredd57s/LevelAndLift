package com.level_and_lift.game.adapters.http;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.outbound.*;
import com.level_and_lift.game.adapters.messaging.EventCodec;
import tools.jackson.databind.ObjectMapper;
import java.net.*;
import java.net.http.*;
import java.time.Duration;
import java.util.Map;
public class RemoteServices implements SessionIdentity,TrainingStatus,ProgressStatus {
    private final String auth,training,progress,secret;private final ObjectMapper json;private final EventCodec codec;
    private final HttpClient client=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build();
    public RemoteServices(String auth,String training,String progress,String secret,ObjectMapper json,EventCodec codec){this.auth=auth;this.training=training;this.progress=progress;this.secret=secret;this.json=json;this.codec=codec;}
    private Map<?,?> get(String url,String header,String value){
        try{
            var result=client.send(HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(3)).header(header,value).GET().build(),HttpResponse.BodyHandlers.ofString());
            if(result.statusCode()==401&&header.equals("Authorization"))throw new GameFailure(401,"Sesión requerida o expirada");
            if(result.statusCode()!=200)throw GameFailure.unavailable("Dependencia temporalmente no disponible");
            return json.readValue(result.body(),Map.class);
        }catch(GameFailure e){throw e;}catch(InterruptedException e){Thread.currentThread().interrupt();throw GameFailure.unavailable("Consulta interrumpida");}catch(Exception e){throw GameFailure.unavailable("Dependencia temporalmente no disponible");}
    }
    public String validate(String bearer){
        if(bearer==null||!bearer.matches("Bearer [A-Za-z0-9_-]{43}"))throw new GameFailure(401,"Sesión requerida o expirada");
        try{var identity=get(auth+"/internal/auth/validate","Authorization",bearer);String user=EventCodec.text(identity,"userId");Model.uuid(user);EventCodec.text(identity,"username");return user;}
        catch(GameFailure e){if(e.status()==400)throw GameFailure.unavailable("Respuesta de Autenticación inválida");throw e;}catch(RuntimeException e){throw GameFailure.unavailable("Respuesta de Autenticación inválida");}
    }
    private void requireSecret(){if(secret.isBlank())throw GameFailure.unavailable("Contrato interno pendiente de configuración");}
    public Settlement lookup(String user,String quest){
        requireSecret();Model.uuid(user);Model.uuid(quest);
        try{
            var data=get(training+"/internal/training/quests/"+quest+"/settlement","X-Service-Token",secret);
            String owner=EventCodec.text(data,"userId"),id=EventCodec.text(data,"questId"),status=EventCodec.text(data,"status");
            if(!owner.equals(user)||!id.equals(quest))throw new IllegalArgumentException();
            Event completion=data.get("completion")==null?null:codec.decode(json.writeValueAsBytes(data.get("completion")));
            return new Settlement(owner,id,status,Boolean.TRUE.equals(data.get("closureFinal")),completion);
        }catch(GameFailure e){throw e;}catch(RuntimeException e){throw GameFailure.unavailable("Estado de Entrenamientos inválido");}
    }
    public Projection lookup(String user){
        requireSecret();Model.uuid(user);
        try{var data=get(progress+"/internal/progress/compliance/"+user,"X-Service-Token",secret);if(!user.equals(EventCodec.text(data,"userId")))throw new IllegalArgumentException();long rev=EventCodec.number(data,"revision");if(rev<1)throw new IllegalArgumentException();var c=EventCodec.compliance(data.get("compliance"));return new Projection(rev,c);}
        catch(GameFailure e){throw e;}catch(RuntimeException e){throw GameFailure.unavailable("Estado de Progreso inválido");}
    }
}
