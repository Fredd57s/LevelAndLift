package com.level_and_lift.auth.ports.outbound;
import com.level_and_lift.auth.core.Session;
import java.time.Instant;
import java.util.Optional;
public interface Sessions {
    void insert(Session session);
    Optional<Session> byHash(String hash);
    boolean revoke(String hash, Instant now);
}
