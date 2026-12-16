package com.level_and_lift.project.core.planning;

import java.time.LocalDate;

public record TrainingPause(String id, String ownerId, LocalDate start, LocalDate end, String reason) {
    public boolean covers(LocalDate date) {
        return !date.isBefore(start) && (end == null || !date.isAfter(end));
    }
}
