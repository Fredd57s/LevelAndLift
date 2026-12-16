package com.level_and_lift.auth.ports.inbound;
public interface Authentication {
    record Login(String id, String username, String token) {}
    record Identity(String userId, String username) {}
    Login register(String username, String password);
    Login login(String username, String password);
    Identity validate(String token);
    void logout(String token);
}
