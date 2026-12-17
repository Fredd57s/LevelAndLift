package com.level_and_lift.game.adapters.messaging;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;
import java.util.*;
import java.nio.charset.StandardCharsets;
import java.util.HexFormat;
import com.level_and_lift.game.core.GameFailure;
import static org.junit.jupiter.api.Assertions.*;
class EventContractTest {
    @Test void sharedVectors()throws Exception{
        var json=new ObjectMapper();var codec=new EventCodec(json);
        try(var stream=getClass().getResourceAsStream("/event-contract-vectors.json")){
            var root=json.readValue(stream,Map.class);
            for(var item:(List<?>)root.get("vectors")){
                var v=(Map<?,?>)item;String name=(String)v.get("name");
                byte[] bytes=Boolean.TRUE.equals(v.get("oversized"))?new byte[EventTopology.MAX_BYTES+1]:v.containsKey("hex")?HexFormat.of().parseHex((String)v.get("hex")):((String)v.get("body")).getBytes(StandardCharsets.UTF_8);
                if(Boolean.TRUE.equals(v.get("valid")))assertEquals("training.completed",codec.decode(bytes).eventType(),name);
                else assertThrows(GameFailure.class,()->codec.decode(bytes),name);
            }
        }
    }
    @Test void boundedRetriesAndProducerHeaderReset(){
        assertEquals(0,EventTopology.retryCount(Map.of("x-event-retry-count",999),true));
        assertEquals(2,EventTopology.retryCount(Map.of("game-retry-count",2),false));
        assertEquals(3,EventTopology.retryCount(Map.of("x-event-retry-count",999),false));
    }
}
