package com.level_and_lift.project.core.progression;

public class StreakManager {

    private int currentStreakDays;

    public StreakManager(int currentStreakDays) {
        this.currentStreakDays = currentStreakDays;
    }

    public double calculateStreakMultiplier() {
        if (currentStreakDays >= 3) {
            double bonus = (currentStreakDays - 2) * 0.10;
            return Math.min(bonus, 0.50);
        }
        return 0.0;
    }

    public void registerWorkoutDay() {
        this.currentStreakDays++;
    }

    public void applyInactivity(int consecutiveInactiveDays) {
        if (consecutiveInactiveDays >= 2) {
            this.currentStreakDays = 0;
        }
    }

    public int getCurrentStreakDays() {
        return currentStreakDays;
    }
}