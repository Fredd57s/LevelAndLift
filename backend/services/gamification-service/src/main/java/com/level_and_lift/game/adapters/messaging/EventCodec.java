package com.level_and_lift.game.adapters.messaging;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.*;
import tools.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Component;
import java.time.*;
import java.util.*;
@Component
public class EventCodec {
    private final ObjectMapper json;
    public EventCodec(ObjectMapper json){this.json=json;}
    @SuppressWarnings("unchecked") public Event decode(byte[] bytes){
        try{
            if(bytes.length>EventTopology.MAX_BYTES)throw new IllegalArgumentException();
            var root=json.readValue(bytes,Map.class);String type=text(root,"eventType"),source=text(root,"source");
            String expected=switch(type){case "user.registered"->"auth-service";case "training.completed","training.paused","training.resumed"->"training-service";case "progress.missed","progress.compliance"->"progress-service";default->throw new IllegalArgumentException();};
            if(!source.equals(expected)||number(root,"version")!=EventTopology.VERSION)throw new IllegalArgumentException();
            String id=text(root,"eventId");Model.uuid(id);Instant at=Instant.parse(text(root,"occurredAt"));
            Map<String,Object> data=(Map<String,Object>)root.get("data");String user=text(data,"userId");Model.uuid(user);
            Completion completed=null;LocalDate missed=null;long revision=0;Compliance compliance=null;com.level_and_lift.game.core.Achievements.PauseChange pause=null;
            if(type.equals("training.completed")){
                double rate=decimal(data,"completionRate");var exercises=new ArrayList<Exercise>();
                for(var item:(List<Map<String,Object>>)data.get("exercises")){
                    int sets=Math.toIntExact(number(item,"sets"));boolean eligible;
                    if(item.containsKey("targetSets")){long target=number(item,"targetSets");if(target<1||target>100)throw new IllegalArgumentException();eligible=sets>=target;}
                    else if(item.containsKey("eligibleForRecord")){if(!(item.get("eligibleForRecord") instanceof Boolean flag))throw new IllegalArgumentException();eligible=flag;}
                    else {if(rate<1)throw new IllegalArgumentException("Partial workouts require per-exercise eligibility");eligible=sets>0;}
                    exercises.add(new Exercise(text(item,"name"),sets,Math.toIntExact(number(item,"reps")),decimal(item,"weightKg"),eligible));
                }
                completed=new Completion(text(data,"questId"),number(data,"revision"),LocalDate.parse(text(data,"scheduledDate")),Instant.parse(text(data,"completedAt")),Math.toIntExact(number(data,"baseXp")),rate,exercises);
            }else if(type.equals("progress.missed"))missed=LocalDate.parse(text(data,"scheduledDate"));
            else if(type.equals("progress.compliance")){revision=number(data,"revision");if(revision<1)throw new IllegalArgumentException();compliance=compliance(data.get("compliance"));}
            if(type.equals("training.paused") || type.equals("training.resumed")) {
                String pauseId=text(data,"pauseId");Model.uuid(pauseId);
                LocalDate start=null,end=null,resumed=null;
                if(type.equals("training.paused")) {
                    start=LocalDate.parse(text(data,"start"));
                    if(data.get("end")!=null)end=LocalDate.parse(text(data,"end"));
                    if(start.isAfter(at.atZone(Model.ZONE).toLocalDate()) || end!=null&&end.isBefore(start))throw new IllegalArgumentException();
                } else {
                    resumed=LocalDate.parse(text(data,"resumedOn"));
                    if(resumed.isAfter(at.atZone(Model.ZONE).toLocalDate()))throw new IllegalArgumentException();
                }
                pause=new com.level_and_lift.game.core.Achievements.PauseChange(pauseId,start,end,resumed);
            }
            return new Event(id,type,at,user,Model.digest(json.writeValueAsString(canonical(root))),completed,missed,revision,compliance,pause);
        }catch(GameFailure e){throw e;}catch(RuntimeException e){throw new GameFailure(400,"Evento incompatible con el contrato v1");}
    }
    private Object canonical(Object value){if(value instanceof Map<?,?> m){var out=new TreeMap<String,Object>();m.forEach((k,v)->out.put((String)k,canonical(v)));return out;}if(value instanceof List<?> xs)return xs.stream().map(this::canonical).toList();return value;}
    public static Compliance compliance(Object value){
        if(!(value instanceof Map<?,?> m))throw new IllegalArgumentException();
        return new Compliance(Math.toIntExact(number(m,"currentDays")),Math.toIntExact(number(m,"bestDays")),Math.toIntExact(number(m,"currentWeeks")),Math.toIntExact(number(m,"bestWeeks")),Math.toIntExact(number(m,"completedDaysThisWeek")),Math.toIntExact(number(m,"plannedDaysThisWeek")),Math.toIntExact(number(m,"pausedSessionsThisWeek")),Math.toIntExact(number(m,"rescheduledSessionsThisWeek")));
    }
    public static String text(Map<?,?> map,String key){Object v=map.get(key);if(!(v instanceof String s)||s.isBlank())throw new IllegalArgumentException();return s;}
    public static long number(Map<?,?> map,String key){Object v=map.get(key);if(!(v instanceof Number n)||!Double.isFinite(n.doubleValue())||n.doubleValue()!=n.longValue())throw new IllegalArgumentException();return n.longValue();}
    public static double decimal(Map<?,?> map,String key){Object v=map.get(key);if(!(v instanceof Number n)||!Double.isFinite(n.doubleValue()))throw new IllegalArgumentException();return n.doubleValue();}
}
