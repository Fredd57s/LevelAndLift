package com.level_and_lift.auth.adapters.security;
import com.level_and_lift.auth.ports.outbound.Tokens;
import java.security.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
public class OpaqueTokens implements Tokens {
    private final SecureRandom random=new SecureRandom();
    public String generate() { byte[] bytes=new byte[32]; random.nextBytes(bytes); return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes); }
    public String fingerprint(String token) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException e) { throw new IllegalStateException(e); }
    }
}
