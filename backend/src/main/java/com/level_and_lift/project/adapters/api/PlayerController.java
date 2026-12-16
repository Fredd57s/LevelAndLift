package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.ports.inbound.GetPlayerStatsUseCase;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
@RestController
@RequestMapping("/api/player")
public class PlayerController {
    private final GetPlayerStatsUseCase stats;
    public PlayerController(GetPlayerStatsUseCase stats) { this.stats = stats; }
    @GetMapping("/stats")
    public ResponseEntity<?> get(@RequestAttribute("userId") String userId) {
        try { return ResponseEntity.ok(stats.execute(userId)); }
        catch (IllegalArgumentException e) { return ResponseEntity.badRequest().body(java.util.Map.of("message", e.getMessage())); }
    }
}
