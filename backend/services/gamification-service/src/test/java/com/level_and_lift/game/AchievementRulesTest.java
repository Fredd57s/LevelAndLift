package com.level_and_lift.game;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Achievements.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.outbound.AchievementStore;
import org.junit.jupiter.api.Test;
import java.time.*;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;
class AchievementRulesTest {
    final String user="550e8400-e29b-41d4-a716-446655440000", pauseId=UUID.randomUUID().toString();
    final Instant now=Instant.parse("2027-01-10T15:00:00Z");
    static class Memory implements AchievementStore {
        Map<Kind,Earned> awards=new EnumMap<>(Kind.class);Map<String,Pause> pauses=new HashMap<>();List<Mission> missions=new ArrayList<>();
        public Map<Kind,Earned> earned(String user){return Map.copyOf(awards);}
        public void unlock(Earned a){awards.putIfAbsent(a.kind(),a);}
        public Optional<Pause> pause(String user,String id){return Optional.ofNullable(pauses.get(id));}
        public void savePause(Pause p){pauses.put(p.pauseId(),p);}
        public List<Pause> pauses(String user){return List.copyOf(pauses.values());}
        public Optional<Mission> missionAfter(String user,Instant boundary){return missions.stream().filter(m->!m.completedAt().isBefore(boundary)).findFirst();}
        public int missionCount(String user,boolean records){return missions.size();}
    }
    @Test void consistencyThresholdIsExactlySevenAndNeverRelocks(){
        var store=new Memory();var service=new AchievementService(store,Clock.fixed(now,Model.ZONE));
        for(int days:new int[]{0,6,7,8}) {
            service.compliance(user,new Projection(days+1,new Compliance(days,days,0,0,0,0,0,0)));
            assertEquals(days>=7,store.awards.containsKey(Kind.CONSISTENCY_7));
        }
        service.compliance(user,new Projection(10,Compliance.empty()));
        var badge=service.summary(Player.initial(user)).achievements().get(2);
        assertTrue(badge.unlocked());assertEquals(7,badge.current());assertEquals(now,badge.unlockedAt());
        assertEquals(4,service.summary(Player.initial(user)).total());assertEquals(25,service.summary(Player.initial(user)).percentage());
    }
    Pause empty(){return new Pause(pauseId,user,null,null,null,null,null);}
    @Test void finitePauseEndIsInclusiveInBusinessTimeZone(){
        var pause=empty().merge(new PauseChange(pauseId,LocalDate.parse("2027-01-01"),LocalDate.parse("2027-01-02"),null),Instant.parse("2027-01-01T14:00:00Z"),false);
        assertEquals(Instant.parse("2027-01-03T05:00:00Z"),pause.returnFrom().orElseThrow());
    }
    @Test void sameDayPauseAndResumeDoNotQualifyAndIndefinitePauseNeedsResume(){
        var day=LocalDate.parse("2027-01-01");var start=Instant.parse("2027-01-01T14:00:00Z");
        var pause=empty().merge(new PauseChange(pauseId,day,null,null),start,false);
        assertTrue(pause.returnFrom().isEmpty());
        pause=pause.merge(new PauseChange(pauseId,null,null,day),start.plusSeconds(3600),true);
        assertTrue(pause.returnFrom().isEmpty());
    }
    @Test void resumeBeforePauseDeliveryWaitsForBothFacts(){
        var resume=Instant.parse("2027-01-03T16:00:00Z");
        var pause=empty().merge(new PauseChange(pauseId,null,null,LocalDate.parse("2027-01-03")),resume,true);
        assertTrue(pause.returnFrom().isEmpty());
        pause=pause.merge(new PauseChange(pauseId,LocalDate.parse("2027-01-01"),null,null),Instant.parse("2027-01-01T16:00:00Z"),false);
        assertEquals(resume,pause.returnFrom().orElseThrow());
    }
    @Test void completionEarlierOnResumeDayDoesNotUnlock(){
        var store=new Memory();var service=new AchievementService(store,Clock.fixed(now,Model.ZONE));
        var pause=empty().merge(new PauseChange(pauseId,LocalDate.parse("2027-01-01"),null,null),Instant.parse("2027-01-01T16:00:00Z"),false);
        store.savePause(pause);store.missions.add(new Mission(UUID.randomUUID().toString(),Instant.parse("2027-01-03T15:59:59Z")));
        var change=new PauseChange(pauseId,null,null,LocalDate.parse("2027-01-03"));
        service.pause(new Event(UUID.randomUUID().toString(),"training.resumed",Instant.parse("2027-01-03T16:00:00Z"),user,"hash",null,null,0,null,change));
        assertFalse(store.awards.containsKey(Kind.COMEBACK));
    }
    @Test void conflictingPauseCannotRewriteEvidence(){
        var day=LocalDate.parse("2027-01-01");var start=Instant.parse("2027-01-01T14:00:00Z");
        var pause=empty().merge(new PauseChange(pauseId,day,null,null),start,false);
        assertEquals(pause,pause.merge(new PauseChange(pauseId,day,null,null),start,false));
        assertThrows(GameFailure.class,()->pause.merge(new PauseChange(pauseId,day.minusDays(1),null,null),start,false));
        assertThrows(GameFailure.class,()->pause.merge(new PauseChange(pauseId,null,null,day.minusDays(1)),start.minusSeconds(1),true));
    }
}
