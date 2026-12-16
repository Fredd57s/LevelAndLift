package com.level_and_lift.game.adapters.http;
import com.level_and_lift.game.core.ReservationReconciler;
import org.springframework.stereotype.Component;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.slf4j.*;
@Component
@ConditionalOnProperty(name="game.reconcile-enabled",havingValue="true",matchIfMissing=true)
public class ReconcileSchedule {
    private static final Logger LOG=LoggerFactory.getLogger(ReconcileSchedule.class);
    private final ReservationReconciler reconciler;
    public ReconcileSchedule(ReservationReconciler reconciler){this.reconciler=reconciler;}
    @Scheduled(fixedDelayString="${game.reconcile-delay-ms:60000}") public void reconcile(){try{for(String quest:reconciler.reconcile())LOG.warn("Reservation {} deferred; canonical settlement unavailable",quest);}catch(RuntimeException e){LOG.warn("Reservation reconciliation deferred: {}",e.getClass().getSimpleName());}}
}
