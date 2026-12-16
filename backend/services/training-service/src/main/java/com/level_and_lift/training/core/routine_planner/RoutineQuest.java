package com.level_and_lift.training.core.routine_planner;

import java.util.List;

public class RoutineQuest {

    private String questId;
    private String planId;
    private java.time.LocalDate originalScheduledDate;
    public String getPlanId() { return planId; }
    public void setPlanId(String value) { planId=value; }
    public java.time.LocalDate getOriginalScheduledDate() { return originalScheduledDate; }
    public void setOriginalScheduledDate(java.time.LocalDate value) { originalScheduledDate=value; }
    public boolean isExcused() { return status==RoutineStatus.PAUSED || status==RoutineStatus.CANCELLED; }
    public void editTargets(String title, List<Exercise> exercises) { this.title=title; this.exercises=exercises; }
    private java.time.Instant completedAt;
    public java.time.Instant getCompletedAt() { return completedAt; }
    public void setCompletedAt(java.time.Instant value) { completedAt=value; }
    private java.time.LocalDate scheduledDate;
    private boolean inactivityReviewed;
    public java.time.LocalDate getScheduledDate(){return scheduledDate;}
    public void setScheduledDate(java.time.LocalDate date){scheduledDate=date;}
    public boolean isInactivityReviewed(){return inactivityReviewed;}
    public void setInactivityReviewed(boolean value){inactivityReviewed=value;}
    private String ownerId;
    public String getOwnerId() { return ownerId; }
    public void setOwnerId(String ownerId) { this.ownerId=ownerId; }
    private String title;
    private List<Exercise> exercises;
    private RoutineStatus status;
    private int baseXpReward;

    public RoutineQuest(String questId, String title, List<Exercise> exercises, int baseXpReward) {
        this.questId = questId;
        this.title = title;
        this.exercises = exercises;
        this.status = RoutineStatus.PENDING;
        this.baseXpReward = baseXpReward;
    }

    public double calculateCompletionRate() {
        if (exercises == null || exercises.isEmpty()) {
            return 0.0;
        }

        long completedCount = exercises.stream()
                .filter(Exercise::isCompleted)
                .count();

        return (double) completedCount / exercises.size();
    }

    public String getQuestId() { return questId; }
    public String getTitle() { return title; }
    public List<Exercise> getExercises() { return exercises; }
    public RoutineStatus getStatus() { return status; }
    public void setStatus(RoutineStatus status) {
        this.status = status;
    }
    public void setQuestId(String questId) {
        this.questId = questId;
    }
    public int getBaseXpReward() { return baseXpReward; }
}
