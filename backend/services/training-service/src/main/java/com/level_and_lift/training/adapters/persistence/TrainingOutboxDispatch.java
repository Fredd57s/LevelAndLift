package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.ports.outbound.TrainingEventPublisher;
import com.level_and_lift.training.ports.outbound.TrainingEventPublisher.Event;
import com.level_and_lift.training.ports.outbound.TrainingEventPublisher.PublicationFailed;
import java.sql.Timestamp;
import java.time.Clock;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

@Component
public class TrainingOutboxDispatch {
    public enum Outcome { EMPTY, PUBLISHED, DEFERRED }

    private static final Logger log = LoggerFactory.getLogger(TrainingOutboxDispatch.class);
    private final JdbcTemplate db;
    private final TrainingEventPublisher publisher;
    private final Clock clock;

    public TrainingOutboxDispatch(JdbcTemplate db, TrainingEventPublisher publisher, Clock clock) {
        this.db = db;
        this.publisher = publisher;
        this.clock = clock;
    }

    @Transactional(rollbackFor = InterruptedException.class)
    public Outcome publishNext() throws InterruptedException {
        var due = db.query("""
            select event_id, event_type, payload, attempts
            from training_outbox
            where published_at is null and next_attempt_at <= ?
            order by occurred_at, event_id limit 1 for update skip locked
            """, (rs, row) -> new Pending(
                new Event(rs.getString(1), rs.getString(2), rs.getString(3)), rs.getInt(4)),
            Timestamp.from(clock.instant()));
        if (due.isEmpty()) {
            return Outcome.EMPTY;
        }

        var row = due.getFirst();
        try {
            publisher.publish(row.event());
        } catch (PublicationFailed failure) {
            int attempts = Math.min(row.attempts(), 30) + 1;
            long delaySeconds = Math.min(300, 1L << Math.min(attempts, 9));
            db.update("""
                update training_outbox set attempts=?, next_attempt_at=?, last_error=?
                where event_id=?
                """, attempts, Timestamp.from(clock.instant().plusSeconds(delaySeconds)),
                failure.reason().name(), row.event().id());
            if (attempts == 1 || attempts == 4) {
                log.warn("Evento {} pendiente. Motivo {}. Próximo intento en {} segundos.",
                    row.event().id(), failure.reason(), delaySeconds);
            }
            return Outcome.DEFERRED;
        }

        // If the SQL commit fails after the confirm, a retry will reuse exactly this event ID.
        db.update("update training_outbox set published_at=?, last_error=null where event_id=?",
            Timestamp.from(clock.instant()), row.event().id());
        return Outcome.PUBLISHED;
    }

    private record Pending(Event event, int attempts) {}
}
