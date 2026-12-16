package com.level_and_lift.auth.adapters.messaging;
import com.level_and_lift.auth.ports.outbound.*;
import com.level_and_lift.auth.core.UserRegistered;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.beans.factory.annotation.Value;
import java.time.*;
import java.sql.Timestamp;
@Component
@ConditionalOnProperty(name="auth.outbox.enabled",havingValue="true",matchIfMissing=true)
public class OutboxPublisher {
    private record Pending(UserRegistered event,int attempts) {}
    private final JdbcTemplate jdbc; private final Transactions transactions; private final EventPublisher publisher; private final Clock clock;
    public OutboxPublisher(JdbcTemplate jdbc,Transactions tx,EventPublisher publisher,Clock clock) { this.jdbc=jdbc;transactions=tx;this.publisher=publisher;this.clock=clock; }
    @Scheduled(fixedDelayString="${auth.outbox.delay-ms:1000}") public void scheduled() {
        try { for(int i=0;i<10 && publishOne();i++) { /* bounded batch */ } }
        catch(RuntimeException ignored) { /* Database failure: retain durable rows for the next cycle; never log credentials. */ }
    }
    public boolean publishOne() {
        return transactions.required(() -> {
            var rows=jdbc.query("SELECT event_id,user_id,occurred_at,attempts FROM auth_outbox WHERE published_at IS NULL AND next_attempt_at<=? ORDER BY occurred_at,event_id LIMIT 1 FOR UPDATE SKIP LOCKED",
                (rs,n) -> new Pending(new UserRegistered(rs.getString(1),rs.getString(2),rs.getTimestamp(3).toInstant()),rs.getInt(4)),Timestamp.from(clock.instant()));
            if(rows.isEmpty())return false;
            var row=rows.getFirst();
            try {
                publisher.publish(row.event());
                jdbc.update("UPDATE auth_outbox SET published_at=? WHERE event_id=?",Timestamp.from(clock.instant()),row.event().eventId());
            } catch(Exception e) {
                if(e instanceof InterruptedException)Thread.currentThread().interrupt();
                long wait=Math.min(300,1L<<Math.min(row.attempts()+1,8));
                jdbc.update("UPDATE auth_outbox SET attempts=attempts+1,next_attempt_at=? WHERE event_id=?",Timestamp.from(clock.instant().plusSeconds(wait)),row.event().eventId());
            }
            return true;
        });
    }
}
