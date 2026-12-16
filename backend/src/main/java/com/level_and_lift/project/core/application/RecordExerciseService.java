package com.level_and_lift.project.core.application;
import com.level_and_lift.project.ports.inbound.RecordExerciseUseCase;
import com.level_and_lift.project.ports.outbound.RoutineQuestRepositoryPort;
import com.level_and_lift.project.core.routine_planner.RoutineStatus;
public class RecordExerciseService implements RecordExerciseUseCase {

    private final RoutineQuestRepositoryPort repository;

    public RecordExerciseService(RoutineQuestRepositoryPort repository) { this.repository=repository; }

    public void execute(String questId,String exerciseId,int sets,int reps,double weightKg) {
        var quest=repository.findById(questId).orElseThrow(() -> new IllegalArgumentException("Quest not found"));
        if (quest.getStatus()==RoutineStatus.COMPLETED) throw new IllegalStateException("Quest already completed");
        if (quest.isExcused()) throw new IllegalStateException("La sesión está pausada o cancelada");
        if (sets>100 || reps>1000 || weightKg>2000) throw new IllegalArgumentException("Registro fuera de rango");
        var exercise=quest.getExercises().stream().filter(e -> e.getId().equals(exerciseId)).findFirst().orElseThrow(() -> new IllegalArgumentException("Exercise not found"));
        exercise.registerExecution(sets,reps,weightKg);
        quest.setStatus(RoutineStatus.IN_PROGRESS);
        repository.save(quest);
    }
}
