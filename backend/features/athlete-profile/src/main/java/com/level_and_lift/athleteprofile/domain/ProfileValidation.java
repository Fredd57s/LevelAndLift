package com.level_and_lift.athleteprofile.domain;

import java.util.*;

public final class ProfileValidation {
    private ProfileValidation() {}
    private static final Set<String> KEYS = Set.of("version", "goal", "experience", "availableDays", "minutesPerSession", "equipment", "sharedFields");
    private static final Set<String> GOALS = Set.of("GENERAL_FITNESS", "STRENGTH", "MUSCLE_GAIN", "ENDURANCE", "MOBILITY");
    private static final Set<String> EXPERIENCE = Set.of("BEGINNER", "INTERMEDIATE", "ADVANCED");
    private static final Set<String> EQUIPMENT = Set.of("BODYWEIGHT", "DUMBBELLS", "BARBELL", "RESISTANCE_BANDS", "MACHINES", "KETTLEBELL", "BENCH", "PULL_UP_BAR");
    public static SportsProfile parse(String owner, Map<String,Object> body) {
        if (body == null || !KEYS.containsAll(body.keySet())) throw invalid("Campos desconocidos en el perfil");
        long version = integer(body.get("version"), "version", 0, Long.MAX_VALUE);
        String goal = choice(body.get("goal"), GOALS, "objetivo");
        String experience = choice(body.get("experience"), EXPERIENCE, "experiencia");
        List<Integer> days = new ArrayList<>();
        for (Object day : array(body.get("availableDays"), "días")) {
            int value = (int)integer(day, "día", 1, 7);
            if (days.contains(value)) throw invalid("No repitas los días");
            days.add(value);
        }
        days.sort(Integer::compareTo);
        Integer minutes = body.get("minutesPerSession") == null ? null : (int)integer(body.get("minutesPerSession"), "minutos por sesión", 10, 180);
        List<String> equipment = choices(body.get("equipment"), EQUIPMENT, "equipamiento");
        List<String> shared = choices(body.get("sharedFields"), Set.of("goal", "experience", "availability", "equipment"), "consentimiento");
        for (String field : shared) {
            boolean present = switch(field) {
                case "goal" -> goal != null;
                case "experience" -> experience != null;
                case "availability" -> !days.isEmpty() || minutes != null;
                case "equipment" -> !equipment.isEmpty();
                default -> false;
            };
            if (!present) throw invalid("Solo puedes compartir campos con datos");
        }
        return new SportsProfile(owner, version, goal, experience, days, minutes, equipment, shared, null);
    }
    private static List<?> array(Object value, String name) {
        if (value == null) return List.of();
        if (!(value instanceof List<?> list) || list.size() > 8) throw invalid("Lista inválida: " + name);
        return list;
    }
    private static List<String> choices(Object value, Set<String> allowed, String name) {
        List<String> result = new ArrayList<>();
        for (Object item : array(value, name)) {
            String itemValue = choice(item, allowed, name);
            if (itemValue == null || result.contains(itemValue)) throw invalid("Valor repetido o vacío: " + name);
            result.add(itemValue);
        }
        return result;
    }
    private static String choice(Object value, Set<String> allowed, String name) {
        if (value == null) return null;
        if (!(value instanceof String text) || !allowed.contains(text)) throw invalid("Valor inválido: " + name);
        return (String)value;
    }
    private static long integer(Object value, String name, long min, long max) {
        if (!(value instanceof Integer || value instanceof Long) || ((Number)value).longValue() < min || ((Number)value).longValue() > max) throw invalid("Valor entero inválido: " + name);
        return ((Number)value).longValue();
    }
    private static IllegalArgumentException invalid(String message) { return new IllegalArgumentException(message); }
}
