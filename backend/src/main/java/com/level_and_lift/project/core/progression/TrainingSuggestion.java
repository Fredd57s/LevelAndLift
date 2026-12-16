package com.level_and_lift.project.core.progression;
import java.time.Instant;
public record TrainingSuggestion(String id,String ownerId,String questId,String fingerprint,String title,String recommendation,Instant createdAt) {}
