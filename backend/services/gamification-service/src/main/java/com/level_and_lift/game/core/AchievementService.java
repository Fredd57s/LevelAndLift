package com.level_and_lift.game.core;
import com.level_and_lift.game.core.Achievements.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.outbound.AchievementStore;
import java.time.*;
import java.util.*;

/** Called inside the same player lock and transaction as the original event/inbox. */
public final class AchievementService {
    private final AchievementStore store;
    private final Clock clock;
    public AchievementService(AchievementStore store,Clock clock) { this.store=store;this.clock=clock; }
    private void unlock(String user,Kind kind,String evidence) {
        store.unlock(new Earned(Model.stableId("achievement:"+user+":"+kind.name()),user,kind,clock.instant(),evidence));
    }
    public void completed(String user,Completion completion,boolean record) {
        unlock(user,Kind.FIRST_MISSION,completion.questId());
        if (record) unlock(user,Kind.FIRST_RECORD,completion.questId());
        if (!store.earned(user).containsKey(Kind.COMEBACK)) for (Pause pause:store.pauses(user)) checkReturn(pause);
    }
    public void compliance(String user,Projection projection) {
        if (projection.compliance().bestDays()>=Kind.CONSISTENCY_7.target) unlock(user,Kind.CONSISTENCY_7,"revision:"+projection.revision());
    }
    public void pause(Event event) {
        PauseChange change=event.pause();
        if (change==null) throw new GameFailure(400,"Falta evidencia de pausa");
        Pause current=store.pause(event.userId(),change.pauseId()).orElse(new Pause(change.pauseId(),event.userId(),null,null,null,null,null));
        Pause next=current.merge(change,event.occurredAt(),event.eventType().equals("training.resumed"));
        store.savePause(next);
        checkReturn(next);
    }
    private void checkReturn(Pause pause) {
        pause.returnFrom().flatMap(boundary->store.missionAfter(pause.userId(),boundary)).ifPresent(mission ->
            unlock(pause.userId(),Kind.COMEBACK,pause.pauseId()+":"+mission.questId()));
    }
    public Summary summary(Player player) {
        var earned=store.earned(player.userId());
        int missions=store.missionCount(player.userId(),false), records=store.missionCount(player.userId(),true);
        var badges=new ArrayList<Badge>();
        for(Kind kind:Kind.values()) {
            Earned award=earned.get(kind);
            int current=switch(kind) { case FIRST_MISSION->missions;case FIRST_RECORD->records;case CONSISTENCY_7->player.compliance().bestDays();case COMEBACK->award==null?0:1; };
            // Persisted awards never relock, including after a later streak reset or projection correction.
            current=Math.min(kind.target,Math.max(current,award==null?0:kind.target));
            badges.add(new Badge(Model.stableId("achievement:"+player.userId()+":"+kind.name()),kind.name(),kind.title,kind.description,kind.condition,
                award!=null,award==null?null:award.unlockedAt(),award==null?null:award.unlockedAt().atZone(Model.ZONE).toLocalDate(),current,kind.target));
        }
        return new Summary(earned.size(),Kind.values().length,earned.size()*100/Kind.values().length,Model.ZONE.getId(),List.copyOf(badges));
    }
}
