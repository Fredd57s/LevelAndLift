package com.level_and_lift.project.core.rpg_engine;

public class PlayerStats {

    private int level;
    private int xp;
    private int hp;
    private java.time.LocalDate lastRecoveryDate;

    public java.time.LocalDate getLastRecoveryDate(){return lastRecoveryDate;}

    public void restoreRecoveryDate(java.time.LocalDate date){lastRecoveryDate=date;}

    public void resetStreak(){streakDays=0;}

    public void recover(java.time.LocalDate today){
        if(today.equals(lastRecoveryDate))throw new IllegalStateException("Ya registraste recuperacion hoy");
        if(hp>=MAX_HP)throw new IllegalStateException("Tu HP ya esta completo");
        hp=Math.min(MAX_HP,hp+25);lastRecoveryDate=today;
    }

    private AthleteRank rank=AthleteRank.NOVICE;
    private int totalPersonalRecords;
    private int streakDays;
    private com.level_and_lift.project.core.progression.ComplianceStreak.Summary compliance;

    public com.level_and_lift.project.core.progression.ComplianceStreak.Summary getCompliance(){return compliance;}

    public void applyCompliance(com.level_and_lift.project.core.progression.ComplianceStreak.Summary value){compliance=value;streakDays=value.currentDays();}

    private java.time.LocalDate lastWorkoutDate;

    public AthleteRank getRank() { return rank; }
    public int getTotalPersonalRecords() { return totalPersonalRecords; }
    public int getStreakDays() { return streakDays; }
    public java.time.LocalDate getLastWorkoutDate() { return lastWorkoutDate; }

    public void restoreProgression(AthleteRank rank,int records,int streak,java.time.LocalDate lastDate) {
        if(records<0 || streak<0)throw new IllegalArgumentException("Invalid progression");
        this.rank=rank==null ? AthleteRank.NOVICE : rank;totalPersonalRecords=records;streakDays=streak;lastWorkoutDate=lastDate;
    }
    public void updateProgression(AthleteRank rank,boolean record,java.time.LocalDate today) {
        this.rank=rank;
        if(record)totalPersonalRecords++;
        if(lastWorkoutDate==null || !lastWorkoutDate.equals(today)) {
            streakDays=lastWorkoutDate!=null && lastWorkoutDate.plusDays(1).equals(today) ? streakDays+1 : 1;
            lastWorkoutDate=today;
        }
    }

    private static final int MAX_HP = 100;
    private static final int HP_PENALTY = 15;

    public PlayerStats(int level, int xp, int hp) {
        this.level = level;
        this.xp = xp;
        this.hp = hp;
    }

    public void completeRoutine(int baseXp, boolean isPersonalRecord) {
        if (isExhausted()) {
            throw new IllegalStateException("Estado crítico: 0 HP. Necesitas recuperación antes de enviar nuevas rutinas de alta exigencia.");
        }

        int finalXp = baseXp;

        if (isPersonalRecord) {
            finalXp += (baseXp * 0.5);
        }

        this.xp += finalXp;
        checkLevelUp();
    }

    private void checkLevelUp() {
        int xpRequired = this.level * 1000;

        while (this.xp >= xpRequired) {
            this.xp -= xpRequired;
            this.level++;
            this.hp = MAX_HP;
            xpRequired = this.level * 1000;
        }
    }


    public void applyInactivityPenalty() {
        this.hp -= HP_PENALTY;
        if (this.hp < 0) {
            this.hp = 0;
        }
    }

    public boolean isExhausted() {
        return this.hp == 0;
    }

    public int getLevel() { return level; }
    public int getXp() { return xp; }
    public int getHp() { return hp; }
}
