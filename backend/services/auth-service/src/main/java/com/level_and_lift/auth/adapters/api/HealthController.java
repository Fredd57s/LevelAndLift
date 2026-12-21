package com.level_and_lift.auth.adapters.api;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import java.util.Map;
@RestController
public class HealthController {
    private final JdbcTemplate jdbc;
    public HealthController(JdbcTemplate jdbc) { this.jdbc=jdbc; }
    @GetMapping("/health") public ResponseEntity<?> health() {
        try { jdbc.queryForObject("SELECT COUNT(*) FROM auth_users WHERE 1=0",Integer.class); jdbc.queryForObject("SELECT COUNT(*) FROM auth_sessions WHERE 1=0",Integer.class); jdbc.queryForObject("SELECT COUNT(*) FROM auth_outbox WHERE 1=0",Integer.class); return ResponseEntity.ok(Map.of("status","UP")); }
        catch (RuntimeException e) { return ResponseEntity.status(503).body(Map.of("status","DOWN")); }
    }
}
