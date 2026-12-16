package com.level_and_lift.project.core.application;
import java.util.*;
import com.level_and_lift.project.ports.inbound.CreateQuestUseCase;
import com.level_and_lift.project.ports.outbound.RoutineQuestRepositoryPort;
import com.level_and_lift.project.core.routine_planner.*;
public class CreateQuestService implements CreateQuestUseCase {
    private final RoutineQuestRepositoryPort quests;
    private final java.time.Clock clock;
    private com.level_and_lift.project.ports.outbound.PlanningRepositoryPort planning;
    public CreateQuestService(RoutineQuestRepositoryPort quests,java.time.Clock clock,com.level_and_lift.project.ports.outbound.PlanningRepositoryPort planning){this(quests,clock);this.planning=planning;}
    public CreateQuestService(RoutineQuestRepositoryPort quests,java.time.Clock clock){this.quests=quests;this.clock=clock;}
    public CreateQuestService(RoutineQuestRepositoryPort quests){this(quests,java.time.Clock.systemUTC());}
    public RoutineQuest execute(String owner,String title,List<Target> targets,java.time.LocalDate scheduledDate){
        var today=java.time.LocalDate.now(clock);
        if(scheduledDate==null)scheduledDate=today;
        if(scheduledDate.isBefore(today) || scheduledDate.isAfter(today.plusYears(1)))throw new IllegalArgumentException("Fecha fuera del periodo permitido");
        if(owner==null || owner.isBlank() || title==null || title.isBlank() || title.length()>120 || targets==null || targets.isEmpty() || targets.size()>50)throw new IllegalArgumentException("Titulo y entre 1 y 50 ejercicios requeridos");
        var exercises=targets.stream().map(t -> {
            if(t==null || t.name()==null || t.name().length()>120 || t.sets()>100 || t.reps()>1000 || t.weightKg()>2000)throw new IllegalArgumentException("Objetivos fuera de rango");
            return new Exercise(UUID.randomUUID().toString(),t.name().trim(),t.sets(),t.reps(),t.weightKg());
        }).toList();
        var q=new RoutineQuest(UUID.randomUUID().toString(),title.trim(),exercises,1000);
        q.setScheduledDate(scheduledDate);q.setOriginalScheduledDate(scheduledDate);q.setOwnerId(owner);
        final var day=scheduledDate;
        if(planning!=null && planning.pauses(owner).stream().anyMatch(p -> p.covers(day)))q.setStatus(RoutineStatus.PAUSED);
        quests.save(q);return q;
    }
}
