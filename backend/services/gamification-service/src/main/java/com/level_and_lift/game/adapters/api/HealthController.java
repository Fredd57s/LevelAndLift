package com.level_and_lift.game.adapters.api;
import org.springframework.web.bind.annotation.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.http.*;
import java.util.Map;
@RestController
public class HealthController {
    private final JdbcTemplate jdbc;
    public HealthController(JdbcTemplate jdbc){this.jdbc=jdbc;}
    @GetMapping("/health") public ResponseEntity<?> health(){try{for(String table:new String[]{"game_players","game_rewards","game_missed_days","game_records","game_reservations","game_inbox","game_outbox","game_achievements","game_achievement_pauses"})jdbc.queryForObject("SELECT COUNT(*) FROM "+table+" WHERE 1=0",Integer.class);return ResponseEntity.ok(Map.of("status","UP"));}catch(RuntimeException e){return ResponseEntity.status(503).body(Map.of("status","DOWN"));}}
}
