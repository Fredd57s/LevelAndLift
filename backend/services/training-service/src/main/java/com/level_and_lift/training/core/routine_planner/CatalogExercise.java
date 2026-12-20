package com.level_and_lift.training.core.routine_planner;

import java.text.Normalizer;
import java.util.Locale;

public record CatalogExercise(
    String id, String name, MuscleGroup muscleGroup, Equipment equipment, Type type, boolean custom
) {
    public enum MuscleGroup { CHEST, BACK, SHOULDERS, ARMS, CORE, GLUTES, LEGS, FULL_BODY, UNSPECIFIED }
    public enum Equipment {
        BODYWEIGHT, BARBELL, DUMBBELLS, RESISTANCE_BANDS, PULL_UP_BAR, MACHINE, KETTLEBELL, UNSPECIFIED
    }
    public enum Type { STRENGTH, CARDIO, MOBILITY, UNSPECIFIED }

    public static String searchName(String name) {
        return Normalizer.normalize(name.strip(), Normalizer.Form.NFD)
            .replaceAll("\\p{M}+", "").toLowerCase(Locale.ROOT);
    }
}
