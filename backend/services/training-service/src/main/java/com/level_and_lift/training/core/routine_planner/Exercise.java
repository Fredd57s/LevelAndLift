package com.level_and_lift.training.core.routine_planner;

public class Exercise {

    private String id;
    private String name;
    private final String catalogId;
    private int targetSets;
    private int targetReps;
    private double targetWeightKg;

    private int completedSets;
    private int completedReps;
    private double completedWeightKg;

    public Exercise(String id, String name, int targetSets, int targetReps, double targetWeightKg) {
        this(id, name, targetSets, targetReps, targetWeightKg, null);
    }

    public Exercise(String id, String name, int targetSets, int targetReps, double targetWeightKg, String catalogId) {
        if (id == null || id.isBlank() || name == null || name.isBlank() || targetSets <= 0 || targetReps <= 0 || !Double.isFinite(targetWeightKg) || targetWeightKg < 0) throw new IllegalArgumentException("Invalid exercise targets");
        this.id = id;
        this.name = name;
        this.catalogId = catalogId;
        this.targetSets = targetSets;
        this.targetReps = targetReps;
        this.targetWeightKg = targetWeightKg;
    }

    public void registerExecution(int completedSets, int completedReps, double completedWeightKg) {
        if (completedSets < 0 || completedReps < 0 || completedWeightKg < 0 || !Double.isFinite(completedWeightKg)) throw new IllegalArgumentException("Invalid exercise execution");
        this.completedSets = completedSets;
        this.completedReps = completedReps;
        this.completedWeightKg = completedWeightKg;
    }

    public boolean isCompleted() {
        return this.completedSets >= this.targetSets;
    }

    public String getId() { return id; }
    public String getName() { return name; }
    public String getCatalogId() { return catalogId; }
    public int getTargetSets() { return targetSets; }
    public int getTargetReps() { return targetReps; }
    public double getTargetWeightKg() { return targetWeightKg; }
    public int getCompletedSets() { return completedSets; }
    public int getCompletedReps() { return completedReps; }
    public double getCompletedWeightKg() { return completedWeightKg; }
}
