package com.level_and_lift.project.ports.inbound;
public interface RecordExerciseUseCase {
    void execute(String questId, String exerciseId, int sets, int reps, double weightKg);
}
