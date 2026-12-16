package com.level_and_lift.auth.adapters.api;
import com.level_and_lift.auth.ports.inbound.Authentication;
import com.level_and_lift.auth.core.AuthFailure;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.*;
import jakarta.servlet.http.HttpServletRequest;
import java.util.Collections;
@RestController
public class AuthenticationController {
    private final Authentication auth;
    public AuthenticationController(Authentication auth) { this.auth=auth; }
    public record Credentials(String username,String password) {}
    @PostMapping("/api/auth/register") public ResponseEntity<Authentication.Login> register(@RequestBody Credentials c) { return ResponseEntity.status(201).body(auth.register(c.username(),c.password())); }
    @PostMapping("/api/auth/login") public Authentication.Login login(@RequestBody Credentials c) { return auth.login(c.username(),c.password()); }
    @PostMapping("/api/auth/logout") public ResponseEntity<Void> logout(HttpServletRequest request) { auth.logout(bearer(request)); return ResponseEntity.noContent().build(); }
    @GetMapping("/internal/auth/validate") public Authentication.Identity validate(HttpServletRequest request) { return auth.validate(bearer(request)); }
    private String bearer(HttpServletRequest request) {
        var values=Collections.list(request.getHeaders(HttpHeaders.AUTHORIZATION));
        if (values.size()!=1 || !values.getFirst().matches("Bearer [^,\\s]+")) throw new AuthFailure(AuthFailure.Kind.INVALID_SESSION);
        return values.getFirst().substring(7);
    }
}
