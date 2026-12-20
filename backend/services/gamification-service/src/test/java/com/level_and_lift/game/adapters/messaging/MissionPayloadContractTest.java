package com.level_and_lift.game.adapters.messaging;

import com.level_and_lift.game.core.GameFailure;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;
import java.nio.file.*;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;

class MissionPayloadContractTest {
    @Test @SuppressWarnings("unchecked") void sharedMissionFactsMatchTheGoldenContract() throws Exception {
        var json=new ObjectMapper();var codec=new EventCodec(json);var results=new ArrayList<Map<String,Object>>();
        try(var input=getClass().getResourceAsStream("/mission-events.json")) {
            assertNotNull(input,"T23 shared fixture must be packaged as a test resource");
            var root=json.readValue(input,Map.class);var vectors=(List<Map<String,Object>>)root.get("vectors");assertEquals(5,vectors.size());
            for(var vector:vectors) {
                String name=(String)vector.get("name");var bytes=json.writeValueAsBytes(vector.get("event"));
                if(!Boolean.TRUE.equals(vector.get("valid"))) {
                    assertThrows(GameFailure.class,()->codec.decode(bytes),name);results.add(Map.of("name",name,"valid",false));continue;
                }
                var event=codec.decode(bytes);var c=event.completion();var facts=new LinkedHashMap<String,Object>();
                facts.put("eventId",event.eventId());facts.put("eventType",event.eventType());facts.put("userId",event.userId());
                facts.put("questId",c.questId());facts.put("revision",c.revision());facts.put("scheduledDate",c.scheduledDate().toString());
                facts.put("completedEpochMs",c.completedAt().toEpochMilli());facts.put("baseXp",c.baseXp());facts.put("completionRate",c.completionRate());
                facts.put("exercises",c.exercises().stream().map(x->Map.of("name",x.name(),"sets",x.sets(),"reps",x.reps(),"weightKg",x.weightKg())).toList());
                assertEquals(vector.get("expected"),json.readValue(json.writeValueAsBytes(facts),Map.class),name);
                assertEquals(vector.get("eligibility"),c.exercises().stream().map(x->x.eligibleForRecord()).toList(),name);
                results.add(Map.of("name",name,"valid",true,"facts",facts));
            }
        }
        String folder=System.getenv("T23_REPORT_DIR");
        if(folder!=null) {Files.createDirectories(Path.of(folder));Files.writeString(Path.of(folder,"java.json"),json.writeValueAsString(Map.of("runId",System.getenv("T23_RUN_ID"),"results",results)));}
    }
}
