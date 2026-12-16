package com.level_and_lift.training.ports.inbound;
import java.util.List;
import com.level_and_lift.training.core.routine_planner.RoutineQuest;
public interface CreateQuestUseCase {
    record Target(String name,int sets,int reps,double weightKg) {}
    RoutineQuest execute(String ownerId,String title,List<Target> targets,java.time.LocalDate scheduledDate);
}
