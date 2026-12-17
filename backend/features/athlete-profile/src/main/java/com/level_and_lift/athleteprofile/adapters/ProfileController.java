package com.level_and_lift.athleteprofile.adapters;

import com.level_and_lift.athleteprofile.application.ProfileService;
import com.level_and_lift.athleteprofile.domain.SportsProfile;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.*;
import org.springframework.beans.factory.annotation.Value;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;
import java.util.*;

@RestController
public final class ProfileController {
    private final ProfileService profiles;
    private final ProfileIdentity identity;
    private final String internalToken;
    public ProfileController(ProfileService profiles, ProfileIdentity identity,
            @Value("${training.profile-context-token:${TRAINING_PROFILE_CONTEXT_TOKEN:}}") String internalToken) {
        this.profiles = profiles; this.identity = identity; this.internalToken = internalToken;
    }
    @GetMapping("/api/athlete/profile") public ResponseEntity<SportsProfile> read(HttpServletRequest request) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(profiles.read(identity.owner(request)));
    }
    @PutMapping("/api/athlete/profile") public ResponseEntity<SportsProfile> update(HttpServletRequest request, @RequestBody Map<String,Object> body) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(profiles.update(identity.owner(request), body));
    }
    @GetMapping("/internal/training/profile-context/{owner}") public ResponseEntity<?> context(HttpServletRequest request, @PathVariable String owner) {
        var headers = Collections.list(request.getHeaders("X-Service-Token"));
        if (internalToken.isBlank() || headers.size() != 1 || !MessageDigest.isEqual(internalToken.getBytes(StandardCharsets.UTF_8), headers.getFirst().getBytes(StandardCharsets.UTF_8))) {
            return ResponseEntity.status(401).cacheControl(CacheControl.noStore()).body(Map.of("message", "Servicio no autorizado"));
        }
        try { UUID.fromString(owner); } catch (IllegalArgumentException ex) { throw new IllegalArgumentException("Identificador inválido"); }
        SportsProfile profile = profiles.read(owner);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(Map.of("context", profile.authorizedContext(), "revision", profile.version()));
    }
    @ExceptionHandler(IllegalArgumentException.class) ResponseEntity<?> invalid(IllegalArgumentException ex) { return error(400, ex.getMessage()); }
    @ExceptionHandler(JdbcProfileStore.ProfileConflict.class) ResponseEntity<?> conflict() { return error(409, "El perfil cambió. Recárgalo antes de guardar"); }
    @ExceptionHandler(org.springframework.web.server.ResponseStatusException.class) ResponseEntity<?> unauthorized(org.springframework.web.server.ResponseStatusException ex) { return error(ex.getStatusCode().value(), ex.getReason()); }
    private ResponseEntity<?> error(int code, String message) { return ResponseEntity.status(code).cacheControl(CacheControl.noStore()).body(Map.of("message", message)); }
}
