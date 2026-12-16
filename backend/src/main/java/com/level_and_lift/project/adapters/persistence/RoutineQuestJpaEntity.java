package com.level_and_lift.project.adapters.persistence;

import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "routine_quests", indexes=@jakarta.persistence.Index(name="idx_quest_owner",columnList="owner_id"))
public class RoutineQuestJpaEntity {
    @jakarta.persistence.Enumerated(jakarta.persistence.EnumType.STRING)
    private com.level_and_lift.project.core.routine_planner.RoutineStatus status;
    @jakarta.persistence.ElementCollection(fetch=jakarta.persistence.FetchType.EAGER)
    @jakarta.persistence.CollectionTable(name="quest_exercises", joinColumns=@jakarta.persistence.JoinColumn(name="quest_id"))
    @jakarta.persistence.OrderColumn(name="exercise_order")
    private java.util.List<ExerciseJpaValue> exercises=new java.util.ArrayList<>();
    public com.level_and_lift.project.core.routine_planner.RoutineStatus getStatus() { return status == null ? com.level_and_lift.project.core.routine_planner.RoutineStatus.PENDING : status; }
    public void setStatus(com.level_and_lift.project.core.routine_planner.RoutineStatus value) { status=value; }
    public java.util.List<ExerciseJpaValue> getExercises() { return exercises; }
    public void setExercises(java.util.List<ExerciseJpaValue> value) { exercises=value; }


    @Id
    private String id;
    private String planId;
    private java.time.LocalDate originalScheduledDate;
    public String getPlanId(){return planId;}
    public void setPlanId(String value){planId=value;}
    public java.time.LocalDate getOriginalScheduledDate(){return originalScheduledDate;}
    public void setOriginalScheduledDate(java.time.LocalDate value){originalScheduledDate=value;}
    private java.time.Instant completedAt;
    public java.time.Instant getCompletedAt() { return completedAt; }
    public void setCompletedAt(java.time.Instant value) { completedAt=value; }
    private java.time.LocalDate scheduledDate;
    private Boolean inactivityReviewed=false;
    public java.time.LocalDate getScheduledDate(){return scheduledDate;}
    public void setScheduledDate(java.time.LocalDate date){scheduledDate=date;}
    public boolean isInactivityReviewed(){return Boolean.TRUE.equals(inactivityReviewed);}
    public void setInactivityReviewed(boolean value){inactivityReviewed=value;}
    @jakarta.persistence.Column(name="owner_id")
    private String ownerId;
    public String getOwnerId() { return ownerId; }
    public void setOwnerId(String ownerId) { this.ownerId=ownerId; }
    private String name;
    private int baseXp;

    public RoutineQuestJpaEntity() {}

    public RoutineQuestJpaEntity(String id, String name, int baseXp) {
        this.id = id;
        this.name = name;
        this.baseXp = baseXp;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getName() { return name; }
    public void setName(String name) { this.name = name; }
    public int getBaseXp() { return baseXp; }
    public void setBaseXp(int baseXp) { this.baseXp = baseXp; }
}
