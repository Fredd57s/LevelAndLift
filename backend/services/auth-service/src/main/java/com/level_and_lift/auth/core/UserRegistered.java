package com.level_and_lift.auth.core;
import java.time.Instant;
public record UserRegistered(String eventId, String userId, Instant occurredAt) {}
