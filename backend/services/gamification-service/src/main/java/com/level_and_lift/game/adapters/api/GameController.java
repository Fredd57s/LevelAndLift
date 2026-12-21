package com.level_and_lift.game.adapters.api;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.level_and_lift.game.ports.outbound.SessionIdentity;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.*;
import org.springframework.beans.factory.annotation.Value;
import jakarta.servlet.http.HttpServletRequest;
import java.util.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
@RestController
public class GameController {
    private final Gamification game;private final SessionIdentity identities;private final String secret;
    public GameController(Gamification game,SessionIdentity identities,@Value("${game.internal-token:}")String secret){this.game=game;this.identities=identities;this.secret=secret;}
    private String user(HttpServletRequest request){var headers=Collections.list(request.getHeaders("Authorization"));if(headers.size()!=1)throw new GameFailure(401,"Sesión requerida o expirada");return identities.validate(headers.getFirst());}
    @GetMapping("/api/player/stats") public Player stats(HttpServletRequest request){return game.stats(user(request));}
    @GetMapping("/api/player/rewards") public ResponseEntity<RewardSummary> rewards(HttpServletRequest request){return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(game.rewards(user(request)));}
    @GetMapping("/api/player/achievements") public ResponseEntity<Achievements.Summary> achievements(HttpServletRequest request){return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(game.achievements(user(request)));}
    @PostMapping("/api/player/recover") public Player recover(HttpServletRequest request){return game.recover(user(request));}
    public record ReserveRequest(String userId) {}
    private void internal(HttpServletRequest request){
        if(secret.isBlank())throw GameFailure.unavailable("Contrato interno pendiente de configuración");
        var headers=Collections.list(request.getHeaders("X-Service-Token"));
        if(headers.size()!=1||!MessageDigest.isEqual(secret.getBytes(StandardCharsets.UTF_8),headers.getFirst().getBytes(StandardCharsets.UTF_8)))throw new GameFailure(403,"Acceso interno requerido");
    }
    @PutMapping("/internal/gamification/reservations/{questId}") public Reservation reserve(@PathVariable String questId,@RequestBody ReserveRequest body,HttpServletRequest request){internal(request);return game.reserve(body.userId(),questId);}
    @DeleteMapping("/internal/gamification/reservations/{questId}") public ResponseEntity<Void> release(@PathVariable String questId,@RequestParam String userId,HttpServletRequest request){internal(request);game.release(userId,questId);return ResponseEntity.noContent().build();}
}
