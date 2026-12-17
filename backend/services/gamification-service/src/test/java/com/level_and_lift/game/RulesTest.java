package com.level_and_lift.game;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.adapters.messaging.EventCodec;
import tools.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import java.time.*;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;
class RulesTest {
    final String user="550e8400-e29b-41d4-a716-446655440000";
    final LocalDate day=LocalDate.of(2026,12,16);
    Player player(int level,int xp,int hp,Rank rank,int records){return new Player(user,level,xp,hp,rank,records,0,null,null,0,Compliance.empty());}
    @Test void missedPenaltyFloorsAtZero(){var p=Player.initial(user);for(int i=0;i<10;i++)p=p.penalize();assertEquals(0,p.hp());assertEquals(1,p.level());assertEquals(0,p.xp());}
    @Test void recoveryCapsAndIsOncePerBusinessDay(){var p=player(1,0,90,Rank.NOVICE,0).recover(day);assertEquals(100,p.hp());assertEquals(day,p.lastRecoveryDate());assertThrows(GameFailure.class,()->p.recover(day));assertThrows(GameFailure.class,()->Player.initial(user).recover(day));}
    @Test void recoveryResetsOnNextDay(){var p=player(1,0,0,Rank.NOVICE,0).recover(day).recover(day.plusDays(1));assertEquals(50,p.hp());}
    @Test void personalRecordBonusRetainsIntegerTruncation(){assertEquals(151,Player.initial(user).reward(101,true,day).xp());assertEquals(101,Player.initial(user).reward(101,false,day).xp());}
    @Test void multiLevelUpSubtractsEachThresholdAndHeals(){var p=player(1,900,0,Rank.NOVICE,0).reward(6100,false,day);assertEquals(4,p.level());assertEquals(1000,p.xp());assertEquals(100,p.hp());}
    @Test void promotionsMatchLegacyOneStepAndRequirements(){assertEquals(Rank.ATHLETE,player(4,3900,90,Rank.NOVICE,2).reward(100,true,day).rank());assertEquals(Rank.NOVICE,player(5,0,90,Rank.NOVICE,1).reward(100,true,day).rank());assertEquals(Rank.GLADIATOR,player(15,0,90,Rank.ATHLETE,9).reward(100,true,day).rank());assertEquals(Rank.ATHLETE,player(15,0,90,Rank.NOVICE,10).reward(100,true,day).rank());}
    @Test void recordCountIncrementsOncePerMission(){assertEquals(4,player(5,0,90,Rank.ATHLETE,3).reward(100,true,day).totalPersonalRecords());}
    @Test void completionDoesNotOverwriteComplianceOwnedByProgress(){var c=new Compliance(3,5,1,2,2,3,1,1);var p=Player.initial(user).project(4,c).reward(100,false,day);assertEquals(3,p.streakDays());assertEquals(c,p.compliance());assertEquals(4,p.complianceRevision());}
    @Test void outOfOrderCompletionDoesNotMoveLastWorkoutBackwards(){var p=Player.initial(user).reward(10,false,day).reward(10,false,day.minusDays(1));assertEquals(day,p.lastWorkoutDate());}
    @Test void businessDayUsesGuayaquil(){assertEquals(day,Instant.parse("2026-12-17T03:00:00Z").atZone(Model.ZONE).toLocalDate());}
    @Test void exerciseVolumeIsNormalizedAndNonFiniteRejected(){var x=new Exercise(" Squat ",3,10,20,true);assertEquals("squat",x.key());assertEquals(600,x.volume());assertThrows(GameFailure.class,()->new Exercise("x",1,1,Double.NaN,true));}
    @Test void stableIdentifiersRepeatAndSeparateKeys(){assertEquals(Model.stableId("record:one"),Model.stableId("record:one"));assertNotEquals(Model.stableId("record:one"),Model.stableId("record:two"));}
    Map<String,Object> event(){return new HashMap<>(Map.of("eventId",UUID.randomUUID().toString(),"eventType","user.registered","version",1,"occurredAt","2026-12-16T12:00:00Z","source","auth-service","data",Map.of("userId",user)));}
    @Test void codecAcceptsContractAndRejectsVersionAndSpoofedSource(){var json=new ObjectMapper();var codec=new EventCodec(json);var e=event();assertEquals(user,codec.decode(json.writeValueAsBytes(e)).userId());e.put("version",2);assertThrows(GameFailure.class,()->codec.decode(json.writeValueAsBytes(e)));e.put("version",1);e.put("source","training-service");assertThrows(GameFailure.class,()->codec.decode(json.writeValueAsBytes(e)));}
    @Test void codecRequiresEligibilityForPartialMissions(){var json=new ObjectMapper();var codec=new EventCodec(json);var e=event();e.put("eventType","training.completed");e.put("source","training-service");var data=new HashMap<String,Object>(Map.of("userId",user,"questId",UUID.randomUUID().toString(),"revision",1,"scheduledDate","2026-12-16","completedAt","2026-12-16T13:00:00Z","baseXp",1000,"completionRate",.8,"exercises",List.of(Map.of("name","Squat","sets",2,"reps",10,"weightKg",20))));e.put("data",data);assertThrows(GameFailure.class,()->codec.decode(json.writeValueAsBytes(e)));data.put("exercises",List.of(Map.of("name","Squat","sets",2,"reps",10,"weightKg",20,"targetSets",3)));assertFalse(codec.decode(json.writeValueAsBytes(e)).completion().exercises().getFirst().eligibleForRecord());}
    @Test void codecRejectsIncompleteComplianceInsteadOfResettingMissingFields(){var json=new ObjectMapper();var codec=new EventCodec(json);var e=event();e.put("eventType","progress.compliance");e.put("source","progress-service");e.put("data",Map.of("userId",user,"revision",1,"compliance",Map.of("currentDays",0)));assertThrows(GameFailure.class,()->codec.decode(json.writeValueAsBytes(e)));e.put("data",Map.of("userId",user,"revision",1,"compliance",Compliance.empty()));assertEquals(Compliance.empty(),codec.decode(json.writeValueAsBytes(e)).compliance());}

}
