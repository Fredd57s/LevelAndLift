package com.level_and_lift.project.ports.inbound;
import java.util.List;
import com.level_and_lift.project.core.routine_planner.RoutineQuest;
public interface CreateQuestUseCase {
    record Target(String name,int sets,int reps,double weightKg) {}
    RoutineQuest execute(String ownerId,String title,List<Target> targets,java.time.LocalDate scheduledDate);
}
