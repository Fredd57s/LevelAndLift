package com.level_and_lift.project.core.progression;

public class StagnationDetector {

    public boolean isStagnated(double volumeWeek1, double volumeWeek2, double volumeWeek3) {
        if(!Double.isFinite(volumeWeek1) || !Double.isFinite(volumeWeek2) || !Double.isFinite(volumeWeek3) || volumeWeek1<=0 || volumeWeek2<=0 || volumeWeek3<=0)return false;
        double variation1to2 = calculateVariation(volumeWeek1, volumeWeek2);
        double variation2to3 = calculateVariation(volumeWeek2, volumeWeek3);

        return variation1to2 <= 0.02 && variation2to3 <= 0.02;
    }

    private double calculateVariation(double oldVolume, double newVolume) {
        if (oldVolume == 0) return 0.0;
        return (newVolume - oldVolume) / oldVolume;
    }

    public double calculateTotalVolume(double weight, int sets, int reps) {
        return weight * sets * reps;
    }
}