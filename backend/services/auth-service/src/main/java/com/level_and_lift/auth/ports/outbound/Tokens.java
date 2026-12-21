package com.level_and_lift.auth.ports.outbound;
public interface Tokens {
    String generate();
    String fingerprint(String token);
}
