package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.ports.inbound.*;
import com.level_and_lift.training.ports.outbound.*;
import com.level_and_lift.training.core.application.*;
import com.level_and_lift.training.core.planning.RoutineTemplate;
import com.level_and_lift.training.core.routine_planner.*;
import java.time.*;
import java.util.*;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.*;

@Component
@Transactional
public class TrainingTransactions implements TrainingPlanningUseCase,Missions,RoutineTemplates {
    private final RoutineQuestRepositoryPort quests;
    private final TrainingPlanningService planning;
    private final MissionService missions;
    private final Rewards rewards;
    private final Clock clock;
    private final RoutineTemplateService templates;

    public TrainingTransactions(RoutineQuestRepositoryPort quests,PlanningRepositoryPort plans,
                                TrainingEvents events,Rewards rewards,Clock clock,ExerciseCatalogPort catalog,
                                RoutineTemplateRepository templateRepository) {
        this.quests=quests;
        this.rewards=rewards;
        this.clock=clock;
        var targets = new ExerciseTargets(catalog);
        templates = new RoutineTemplateService(templateRepository, quests, targets);
        planning=new TrainingPlanningService(quests,plans,clock,events,targets,templates);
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

    @Override
    public RoutineTemplate createTemplate(String owner, Draft draft) {
        quests.lock(owner);
        return templates.createTemplate(owner, draft);
    }

    @Override
    @Transactional(readOnly = true)
    public List<RoutineTemplate> listTemplates(String owner) {
        return templates.listTemplates(owner);
    }

    @Override
    @Transactional(readOnly = true)
    public RoutineTemplate getTemplate(String owner, String id) {
        return templates.getTemplate(owner, id);
    }

    @Override
    public RoutineTemplate editTemplate(String owner, String id, Update update) {
        quests.lock(owner);
        return templates.editTemplate(owner, id, update);
    }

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
