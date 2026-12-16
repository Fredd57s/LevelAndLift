package com.level_and_lift.auth.core;
import java.time.Instant;
public record Account(String id, String username, String passwordHash, Instant createdAt) {}
