package com.level_and_lift.game.adapters.messaging;
import tools.jackson.databind.ObjectMapper;
import java.util.*;
public final class EventTopology {
    private static final Map<?,?> CONTRACT=load();
    private static final Map<?,?> SPEC=(Map<?,?>)((Map<?,?>)CONTRACT.get("consumers")).get("gamification-service");
    public static final int VERSION=((Number)CONTRACT.get("eventVersion")).intValue();
    public static final int MAX_BYTES=((Number)CONTRACT.get("maxBodyBytes")).intValue();
    public static final int MAX_RETRIES=((Number)CONTRACT.get("maxRetries")).intValue();
    public static String field(String name){return (String)SPEC.get(name);}
    public static List<String> bindings(){return ((List<?>)SPEC.get("bindings")).stream().map(String.class::cast).toList();}
    public static int[] delays(){return ((List<?>)CONTRACT.get("retryDelaysMs")).stream().mapToInt(n->((Number)n).intValue()).toArray();}
    public static int retryCount(Map<String,Object> headers,boolean publicDelivery){
        if(publicDelivery)return 0;
        Object value=headers.getOrDefault("x-event-retry-count",headers.get(field("retryHeader")));
        if(!(value instanceof Number n)||!Double.isFinite(n.doubleValue())||n.doubleValue()!=n.longValue())return 0;
        return (int)Math.min(MAX_RETRIES,Math.max(0,n.longValue()));
    }
    private static Map<?,?> load(){
        try(var stream=EventTopology.class.getResourceAsStream("/events-topology.json")){
            if(stream==null)throw new IllegalStateException("Missing event topology contract");
            return new ObjectMapper().readValue(stream,Map.class);
        }catch(Exception e){throw new IllegalStateException("Cannot load event topology contract",e);}
    }
    private EventTopology(){}
}
