package com.level_and_lift.training.core.planning;

import java.time.LocalDate;

/** A finite recurrence. Every generated session keeps its own exercise snapshot. */
public record TrainingPlan(String id, String ownerId, String requestKey, String fingerprint,
                           LocalDate start, LocalDate end, int intervalWeeks, String weekdays) {}
