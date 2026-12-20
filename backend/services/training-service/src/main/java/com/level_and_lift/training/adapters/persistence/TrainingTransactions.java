package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.ports.inbound.*;
import com.level_and_lift.training.ports.outbound.*;
import com.level_and_lift.training.core.application.*;
import com.level_and_lift.training.core.routine_planner.*;
import java.time.*;
import java.util.*;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.*;

@Component
@Transactional
public class TrainingTransactions implements TrainingPlanningUseCase,Missions {
    private final RoutineQuestRepositoryPort quests;
    private final TrainingPlanningService planning;
    private final MissionService missions;
    private final Rewards rewards;
    private final Clock clock;

    public TrainingTransactions(RoutineQuestRepositoryPort quests,PlanningRepositoryPort plans,
                                TrainingEvents events,Rewards rewards,Clock clock,ExerciseCatalogPort catalog) {
        this.quests=quests;
        this.rewards=rewards;
        this.clock=clock;
        planning=new TrainingPlanningService(quests,plans,clock,events,catalog);
        missions=new MissionService(quests,events,clock);
    }

    public Object execute(String owner,Command command) {
        quests.lock(owner);
        return planning.execute(owner,command);
    }

    public RoutineQuest execute(String owner,String title,List<Target> targets,LocalDate date) {
        var day=date==null?LocalDate.now(clock):date;
        var command=new Schedule(UUID.randomUUID().toString(),title,targets,List.of(day),null,null,null,1);
        return (RoutineQuest)((List<?>)execute(owner,command)).getFirst();
    }

    @Transactional(readOnly=true)
    public List<RoutineQuest> list(String owner) {return quests.findByOwnerId(owner);}

    public void record(String owner,String id,String exercise,int sets,int reps,double weight) {
        quests.lock(owner);
        missions.record(owner,id,exercise,sets,reps,weight);
    }

    public void complete(String owner,String id) {
        quests.lock(owner);
        var quest=missions.eligible(owner,id);
        rewards.reserve(owner,id);
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            public void afterCompletion(int status) {
                if(status==STATUS_ROLLED_BACK) rewards.release(owner,id);
            }
        });
        missions.complete(quest);
    }
}
