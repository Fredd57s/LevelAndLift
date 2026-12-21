package com.level_and_lift.athleteprofile.domain;

import java.time.Instant;
import java.util.*;

public record SportsProfile(String ownerId, long version, String goal, String experience,
        List<Integer> availableDays, Integer minutesPerSession, List<String> equipment,
        List<String> trainingAdaptations, String trainingAdaptationNotes, List<String> sharedFields, Instant updatedAt) {
    public SportsProfile {
        availableDays = List.copyOf(availableDays);
        equipment = List.copyOf(equipment);
        trainingAdaptations = List.copyOf(trainingAdaptations);
        sharedFields = List.copyOf(sharedFields);
    }
    public static SportsProfile empty(String owner) {
        return new SportsProfile(owner, 0, null, null, List.of(), null, List.of(), List.of(), null, List.of(), null);
    }
    /** Only this explicit allowlist can cross the AI boundary. No identity or metadata. */
    public Map<String,Object> authorizedContext() {
        Map<String,Object> result = new LinkedHashMap<>();
        if (sharedFields.contains("goal") && goal != null) result.put("goal", goal);
        if (sharedFields.contains("experience") && experience != null) result.put("experience", experience);
        if (sharedFields.contains("availability")) {
            if (!availableDays.isEmpty()) result.put("availableDays", availableDays);
            if (minutesPerSession != null) result.put("minutesPerSession", minutesPerSession);
        }
        if (sharedFields.contains("equipment") && !equipment.isEmpty()) result.put("equipment", equipment);
        if (sharedFields.contains("trainingAdaptations") && !trainingAdaptations.isEmpty()) {
            result.put("trainingAdaptations", trainingAdaptations);
        }
        if (sharedFields.contains("trainingAdaptationNotes") && trainingAdaptationNotes != null) {
            result.put("trainingAdaptationNotes", trainingAdaptationNotes);
        }
        return Collections.unmodifiableMap(result);
    }
}
