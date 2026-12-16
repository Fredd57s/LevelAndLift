package com.level_and_lift.project.adapters.persistence;
import jakarta.persistence.Embeddable;
import com.level_and_lift.project.core.routine_planner.Exercise;
@Embeddable
public class ExerciseJpaValue {
    private String exerciseId;
    private String exerciseName;
    private int targetSets;
    private int targetReps;
    private double targetWeightKg;
    private int completedSets;
    private int completedReps;
    private double completedWeightKg;
    public ExerciseJpaValue() {}
    public ExerciseJpaValue(Exercise e) {
        exerciseId=e.getId(); exerciseName=e.getName(); targetSets=e.getTargetSets();
        targetReps=e.getTargetReps(); targetWeightKg=e.getTargetWeightKg();
        completedSets=e.getCompletedSets(); completedReps=e.getCompletedReps(); completedWeightKg=e.getCompletedWeightKg();
    }
    public Exercise toDomain() {
        Exercise e=new Exercise(exerciseId,exerciseName,targetSets,targetReps,targetWeightKg);
        e.registerExecution(completedSets,completedReps,completedWeightKg); return e;
    }
}
