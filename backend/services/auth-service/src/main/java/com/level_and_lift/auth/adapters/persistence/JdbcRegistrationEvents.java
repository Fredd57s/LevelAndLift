package com.level_and_lift.auth.adapters.persistence;
import com.level_and_lift.auth.core.UserRegistered;
import com.level_and_lift.auth.ports.outbound.RegistrationEvents;
import org.springframework.jdbc.core.JdbcTemplate;
import java.sql.Timestamp;
public class JdbcRegistrationEvents implements RegistrationEvents {
    private final JdbcTemplate jdbc;
    public JdbcRegistrationEvents(JdbcTemplate jdbc) { this.jdbc=jdbc; }
    public void append(UserRegistered e) { jdbc.update("INSERT INTO auth_outbox(event_id,user_id,occurred_at,next_attempt_at) VALUES(?,?,?,?)",e.eventId(),e.userId(),Timestamp.from(e.occurredAt()),Timestamp.from(e.occurredAt())); }
}
