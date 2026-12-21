package com.level_and_lift.auth.core;
import java.time.Instant;
public record Session(String tokenHash, String userId, Instant createdAt, Instant expiresAt, Instant revokedAt) {
    public boolean activeAt(Instant now) { return revokedAt == null && expiresAt.isAfter(now); }
}
