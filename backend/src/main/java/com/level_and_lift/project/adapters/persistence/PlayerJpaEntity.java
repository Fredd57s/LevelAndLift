package com.level_and_lift.project.adapters.persistence;

import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "players")
public class PlayerJpaEntity {

    @Id
    private String id;

    private int playerLevel;
    private int currentXp;
    private int currentHp;
    @jakarta.persistence.Enumerated(jakarta.persistence.EnumType.STRING)
    private com.level_and_lift.project.core.rpg_engine.AthleteRank rank;
    private Integer totalPersonalRecords;
    private Integer streakDays;
    private java.time.LocalDate lastWorkoutDate;
    private java.time.LocalDate lastRecoveryDate;
    public java.time.LocalDate getLastRecoveryDate(){return lastRecoveryDate;}

    public com.level_and_lift.project.core.rpg_engine.AthleteRank getRank(){return rank;}
    public int getTotalPersonalRecords(){return totalPersonalRecords==null?0:totalPersonalRecords;}
    public int getStreakDays(){return streakDays==null?0:streakDays;}
    public java.time.LocalDate getLastWorkoutDate(){return lastWorkoutDate;}
    public void setProgression(com.level_and_lift.project.core.rpg_engine.PlayerStats stats){lastRecoveryDate=stats.getLastRecoveryDate();rank=stats.getRank();totalPersonalRecords=stats.getTotalPersonalRecords();streakDays=stats.getStreakDays();lastWorkoutDate=stats.getLastWorkoutDate();}

    public PlayerJpaEntity() {}

    public PlayerJpaEntity(String id, int playerLevel, int currentXp, int currentHp) {
        this.id = id;
        this.playerLevel = playerLevel;
        this.currentXp = currentXp;
        this.currentHp = currentHp;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public int getPlayerLevel() { return playerLevel; }
    public void setPlayerLevel(int playerLevel) { this.playerLevel = playerLevel; }
    public int getCurrentXp() { return currentXp; }
    public void setCurrentXp(int currentXp) { this.currentXp = currentXp; }
    public int getCurrentHp() { return currentHp; }
    public void setCurrentHp(int currentHp) { this.currentHp = currentHp; }
}