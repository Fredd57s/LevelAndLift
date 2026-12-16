package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.ports.outbound.*;
import com.level_and_lift.project.core.application.ReviewInactivityService;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import jakarta.persistence.*;
import java.time.*;
@RestController
@RequestMapping("/api/player")
public class RecoveryController {
    private final PlayerRepositoryPort players;private final RoutineQuestRepositoryPort quests;private final Clock clock;private final TransactionTemplate tx;private final EntityManager em;
    public RecoveryController(PlayerRepositoryPort p,RoutineQuestRepositoryPort q,Clock c,PlatformTransactionManager m,EntityManager em){players=p;quests=q;clock=c;tx=new TransactionTemplate(m);this.em=em;}
    @PostMapping("/recover") public ResponseEntity<?> recover(@RequestAttribute("userId")String user){
        try{return ResponseEntity.ok(tx.execute(status -> {
            em.find(com.level_and_lift.project.adapters.persistence.PlayerJpaEntity.class,user,LockModeType.PESSIMISTIC_WRITE);
            var stats=players.findByUserId(user).orElseThrow();
            new ReviewInactivityService(quests,clock).review(user,stats);stats.recover(LocalDate.now(clock));players.save(user,stats);return stats;
        }));}catch(IllegalStateException e){return ResponseEntity.status(409).body(java.util.Map.of("message",e.getMessage()));}
    }
}
