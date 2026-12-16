package com.level_and_lift.project.core.rpg_engine;

public class RpgDomainService {

    private static final int ATHLETE_LEVEL_REQ = 5;
    private static final int ATHLETE_RECORDS_REQ = 3;

    private static final int GLADIATOR_LEVEL_REQ = 15;
    private static final int GLADIATOR_RECORDS_REQ = 10;

    public AthleteRank processMissionCompletion(PlayerStats stats, int baseXp, boolean isPersonalRecord,
                                                AthleteRank currentRank, int totalPersonalRecords) {

        stats.completeRoutine(baseXp, isPersonalRecord);

        int updatedRecords = isPersonalRecord ? totalPersonalRecords + 1 : totalPersonalRecords;

        return evaluateRankPromotion(stats.getLevel(), updatedRecords, currentRank);
    }

    private AthleteRank evaluateRankPromotion(int currentLevel, int totalRecords, AthleteRank currentRank) {
        if (currentRank == AthleteRank.NOVICE
                && currentLevel >= ATHLETE_LEVEL_REQ
                && totalRecords >= ATHLETE_RECORDS_REQ) {
            return AthleteRank.ATHLETE;
        }

        if (currentRank == AthleteRank.ATHLETE
                && currentLevel >= GLADIATOR_LEVEL_REQ
                && totalRecords >= GLADIATOR_RECORDS_REQ) {
            return AthleteRank.GLADIATOR;
        }

        return currentRank;
    }
}