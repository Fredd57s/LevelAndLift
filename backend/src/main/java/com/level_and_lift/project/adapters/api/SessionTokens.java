package com.level_and_lift.project.adapters.api;
import org.springframework.stereotype.Component;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
@Component
public class SessionTokens {
    private record Session(String userId,Instant expires) {}
    private final Map<String,Session> sessions=new ConcurrentHashMap<>();
    public String issue(String userId) {
        sessions.entrySet().removeIf(e -> !e.getValue().expires().isAfter(Instant.now()));
        byte[] bytes=new byte[32];new SecureRandom().nextBytes(bytes);
        String token=Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        sessions.put(token,new Session(userId,Instant.now().plusSeconds(28800)));return token;
    }
    public String resolve(String token) {
        Session s=sessions.get(token);
        if(s==null)return null;
        if(!s.expires().isAfter(Instant.now())){sessions.remove(token);return null;}
        return s.userId();
    }
    public void revoke(String token){sessions.remove(token);}
}
