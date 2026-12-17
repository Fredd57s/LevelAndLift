package com.level_and_lift.training.adapters.messaging;

import com.level_and_lift.training.adapters.persistence.TrainingOutboxDispatch;
import com.level_and_lift.training.adapters.persistence.TrainingOutboxDispatch.Outcome;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
@EnableScheduling
@ConditionalOnProperty(name = "training.outbox.enabled", havingValue = "true", matchIfMissing = true)
public class TrainingOutboxWorker {
    private static final Logger log = LoggerFactory.getLogger(TrainingOutboxWorker.class);
    private final TrainingOutboxDispatch dispatch;

    public TrainingOutboxWorker(TrainingOutboxDispatch dispatch) {
        this.dispatch = dispatch;
    }

    @Scheduled(fixedDelayString = "${training.outbox.poll-ms:1000}")
    public void tick() {
        try {
            for (int sent = 0; sent < 20; sent++) {
                if (dispatch.publishNext() != Outcome.PUBLISHED) {
                    break;
                }
            }
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
        } catch (RuntimeException failure) {
            // Exceptions from JDBC can include credentials or data. Only log the class.
            log.warn("No se pudo consultar el outbox de Entrenamientos. Se reintentará. ({})",
                failure.getClass().getSimpleName());
        }
    }
}
