package com.level_and_lift.project;

import com.level_and_lift.project.core.application.*;
import com.level_and_lift.project.core.planning.*;
import com.level_and_lift.project.core.progression.*;
import com.level_and_lift.project.core.routine_planner.*;
import com.level_and_lift.project.core.rpg_engine.PlayerStats;
import com.level_and_lift.project.ports.inbound.*;
import com.level_and_lift.project.ports.outbound.*;
import org.junit.jupiter.api.Test;
import java.time.*;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class PlanningRulesTest {
    final Clock clock=Clock.fixed(Instant.parse("2026-11-03T16:00:00Z"),ZoneId.of("America/Guayaquil"));
    final LocalDate today=LocalDate.now(clock);
    final Map<String,RoutineQuest> data=new LinkedHashMap<>();
    final Map<String,TrainingPlan> plans=new HashMap<>();
    final Map<String,TrainingPause> pauses=new HashMap<>();
    final RoutineQuestRepositoryPort quests=new RoutineQuestRepositoryPort(){
        public Optional<RoutineQuest> findById(String id){return Optional.ofNullable(data.get(id));}
        public void save(RoutineQuest q){data.put(q.getQuestId(),q);}
        public List<RoutineQuest> findAll(){return new ArrayList<>(data.values());}
    };
    final PlanningRepositoryPort planning=new PlanningRepositoryPort(){
        public Optional<TrainingPlan> findPlan(String owner,String key){return plans.values().stream().filter(p -> p.ownerId().equals(owner) && p.requestKey().equals(key)).findFirst();}
        public void savePlan(TrainingPlan p){plans.put(p.id(),p);}
        public List<TrainingPause> pauses(String owner){return pauses.values().stream().filter(p -> p.ownerId().equals(owner)).toList();}
        public void savePause(TrainingPause p){pauses.put(p.id(),p);}
    };
    final TrainingPlanningService service=new TrainingPlanningService(quests,planning,clock);
    final List<CreateQuestUseCase.Target> targets=List.of(new CreateQuestUseCase.Target("Sentadilla",3,10,20));
    @SuppressWarnings("unchecked") List<RoutineQuest> schedule(String owner,String key,List<LocalDate> dates){return (List<RoutineQuest>)service.execute(owner,new TrainingPlanningUseCase.Schedule(key,"Piernas",targets,dates,null,null,null,1));}
    RoutineQuest session(String id,LocalDate day,boolean complete){
        var q=new RoutineQuest(id,"Rutina",List.of(new Exercise(id+"e","Squat",1,10,20)),1000);
        q.setOwnerId("u");q.setScheduledDate(day);
        if(complete){q.setStatus(RoutineStatus.COMPLETED);q.setCompletedAt(day.atTime(12,0).atZone(clock.getZone()).toInstant());}
        quests.save(q);return q;
    }
    @Test void recurrenceIsFiniteIndependentAndRetrySafe(){
        var request=new TrainingPlanningUseCase.Schedule("key","Piernas",targets,null,today,today.plusWeeks(2),List.of(2,4),1);
        service.execute("u",request);assertEquals(5,data.size());
        assertEquals(5,data.values().stream().map(q -> q.getExercises().getFirst().getId()).distinct().count());
        service.execute("u",request);assertEquals(5,data.size());
        assertThrows(IllegalStateException.class,() -> schedule("u","key",List.of(today)));
        assertThrows(IllegalArgumentException.class,() -> schedule("u","past",List.of(today.minusDays(1))));
    }
    @Test void copyWeekPreservesDifferentRoutinesAndAvoidsDuplicates(){
        schedule("u","one",List.of(today,today.plusDays(2)));
        service.execute("u",new TrainingPlanningUseCase.CopyWeek("copy",today,2));assertEquals(6,data.size());
        service.execute("u",new TrainingPlanningUseCase.CopyWeek("copy2",today,2));assertEquals(6,data.size());
    }
    @Test void pauseIsNeutralIncludesNewSessionsAndResumeDoesNotMoveHistory(){
        var sessions=schedule("u","one",List.of(today,today.plusDays(3)));
        service.execute("u",new TrainingPlanningUseCase.Pause(null,"HEALTH"));
        assertTrue(sessions.stream().allMatch(RoutineQuest::isExcused));
        var more=schedule("u","two",List.of(today.plusDays(4)));assertEquals(RoutineStatus.PAUSED,more.getFirst().getStatus());
        assertThrows(IllegalStateException.class,() -> new RecordExerciseService(quests).execute(sessions.getFirst().getQuestId(),sessions.getFirst().getExercises().getFirst().getId(),3,10,20));
        var player=new PlayerStats(1,0,100);new ReviewInactivityService(quests,Clock.offset(clock,Duration.ofDays(2))).review("u",player);assertEquals(100,player.getHp());
        new TrainingPlanningService(quests,planning,Clock.offset(clock,Duration.ofDays(2))).execute("u",new TrainingPlanningUseCase.Resume());
        assertEquals(RoutineStatus.PAUSED,sessions.getFirst().getStatus());assertEquals(RoutineStatus.PENDING,sessions.get(1).getStatus());
    }
    @Test void changesAreOwnedPreserveExecutionsAndCanCancelSeries(){
        var list=schedule("u","one",List.of(today,today.plusDays(2)));
        var q=list.getFirst();var id=q.getQuestId();
        assertThrows(IllegalArgumentException.class,() -> service.execute("other",new TrainingPlanningUseCase.ChangeSession(id,today.plusDays(1),null,null,false,false)));
        service.execute("u",new TrainingPlanningUseCase.ChangeSession(id,today.plusDays(1),null,null,true,false));
        assertEquals(today,q.getOriginalScheduledDate());assertEquals(today.plusDays(3),list.get(1).getScheduledDate());
        q.getExercises().getFirst().registerExecution(1,10,20);
        assertThrows(IllegalStateException.class,() -> service.execute("u",new TrainingPlanningUseCase.ChangeSession(id,null,null,targets,false,false)));
        service.execute("u",new TrainingPlanningUseCase.ChangeSession(id,null,null,null,true,true));assertTrue(list.stream().allMatch(RoutineQuest::isExcused));
    }
    @Test void dailyAndWeeklyStreaksRequireAllSessionsAndIgnoreRestAndPauses(){
        session("a",today.minusWeeks(2),true);session("b",today.minusWeeks(1),true);
        var paused=session("pause",today.minusDays(6),false);paused.setStatus(RoutineStatus.PAUSED);
        session("c",today,true);var second=session("d",today,false);
        var result=new ComplianceStreak().calculate(quests.findAll(),clock);
        assertEquals(2,result.currentDays());assertEquals(2,result.currentWeeks());assertEquals(0,result.completedDaysThisWeek());
        second.setStatus(RoutineStatus.COMPLETED);second.setCompletedAt(clock.instant());
        result=new ComplianceStreak().calculate(quests.findAll(),clock);assertEquals(3,result.currentDays());assertEquals(3,result.currentWeeks());
        var late=session("late",today.minusDays(1),true);late.setCompletedAt(clock.instant());
        result=new ComplianceStreak().calculate(quests.findAll(),clock);assertEquals(1,result.currentDays());assertEquals(2,result.bestDays());
    }
    @Test void recommendationsAreContextualCachedAndDoNotLeakAccountIdentity(){
        var q=schedule("private-owner","one",List.of(today)).getFirst();
        var ai=mock(AiRecommendationPort.class);when(ai.isAvailable()).thenReturn(true);when(ai.requestSuggestion(anyString(),anyString())).thenReturn("Prueba una variación conservadora.");
        var saved=new ArrayList<TrainingSuggestion>();
        SuggestionRepositoryPort repository=new SuggestionRepositoryPort(){public List<TrainingSuggestion> recent(String o){return saved.stream().filter(s -> s.ownerId().equals(o)).toList();}public void save(TrainingSuggestion s){saved.add(s);}};
        var progression=new ProgressionService(quests,planning,repository,ai,clock);
        var first=progression.recommend("private-owner",q.getQuestId(),null);
        assertEquals(first.id(),progression.recommend("private-owner",q.getQuestId(),null).id());
        verify(ai,times(1)).requestSuggestion(eq("private-owner"),argThat(s -> s.contains("Sentadilla") && !s.contains("private-owner")));
        assertThrows(IllegalArgumentException.class,() -> progression.recommend("other",q.getQuestId(),null));
        assertEquals(1,saved.size());
    }
}
