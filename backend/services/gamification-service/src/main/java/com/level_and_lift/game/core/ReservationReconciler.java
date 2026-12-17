package com.level_and_lift.game.core;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.level_and_lift.game.ports.outbound.*;
import java.time.*;
import java.util.*;
public class ReservationReconciler {
    private final Store store;private final Gamification game;private final TrainingStatus training;private final Clock clock;
    public ReservationReconciler(Store store,Gamification game,TrainingStatus training,Clock clock){this.store=store;this.game=game;this.training=training;this.clock=clock;}
    public List<String> reconcile(){
        var deferred=new ArrayList<String>();
        for(var r:store.pendingBefore(clock.instant().minusSeconds(300),20)){
            try{
                var status=training.lookup(r.userId(),r.questId());
                if(!status.userId().equals(r.userId())||!status.questId().equals(r.questId()))throw GameFailure.conflict("Respuesta de misión ajena");
                if(status.status().equals("COMPLETED")){
                    var e=status.completion();
                    if(e==null||!e.eventType().equals("training.completed")||!e.userId().equals(r.userId())||e.completion()==null||!e.completion().questId().equals(r.questId()))throw GameFailure.unavailable("Falta evento canónico para reconciliar");
                    game.consume(e);
                }else if(status.closureFinal()&&(status.status().equals("CANCELLED")||status.status().equals("FAILED")))game.release(r.userId(),r.questId());
                // Pending/unknown/in-flight closure is deliberately retained, never expired by a timer.
            }catch(RuntimeException e){deferred.add(r.questId());}
        }
        return List.copyOf(deferred);
    }
}
