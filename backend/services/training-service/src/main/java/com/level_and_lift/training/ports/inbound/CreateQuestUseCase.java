package com.level_and_lift.training.ports.inbound;
import java.util.List;
import com.level_and_lift.training.core.routine_planner.RoutineQuest;
public interface CreateQuestUseCase {
    record Target(String name, int sets, int reps, double weightKg, String catalogId) {
        public Target(String name, int sets, int reps, double weightKg) {
            this(name, sets, reps, weightKg, null);
        }

        @Override
        public String toString() {
            // Stored planning fingerprints include the previous record format for name-only clients.
            String legacy = "Target[name=" + name + ", sets=" + sets + ", reps=" + reps + ", weightKg=" + weightKg;
            return legacy + (catalogId == null ? "]" : ", catalogId=" + catalogId + "]");
        }
    }
    RoutineQuest execute(String ownerId,String title,List<Target> targets,java.time.LocalDate scheduledDate);
}
