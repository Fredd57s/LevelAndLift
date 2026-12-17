package com.level_and_lift.auth.ports.outbound;
public interface Passwords {
    String encode(String password);
    boolean matches(String password, String stored);
    boolean supported(String stored);
}
