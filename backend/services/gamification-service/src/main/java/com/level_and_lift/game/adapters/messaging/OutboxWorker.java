package com.level_and_lift.game.adapters.messaging;
import com.level_and_lift.game.core.Model.Outgoing;
import com.level_and_lift.game.ports.outbound.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import tools.jackson.databind.ObjectMapper;
import org.slf4j.*;
import java.sql.Timestamp;
import java.time.Clock;
import java.util.Map;
@Component
@ConditionalOnProperty(name="game.messaging-enabled",havingValue="true",matchIfMissing=true)
public class OutboxWorker {
    private static final Logger LOG=LoggerFactory.getLogger(OutboxWorker.class);
    private final JdbcTemplate jdbc;private final Transactions tx;private final EventPublisher publisher;private final Clock clock;private final ObjectMapper json;
    private record Row(Outgoing event,int attempts){}
    public OutboxWorker(JdbcTemplate jdbc,Transactions tx,EventPublisher publisher,Clock clock,ObjectMapper json){this.jdbc=jdbc;this.tx=tx;this.publisher=publisher;this.clock=clock;this.json=json;}
    @Scheduled(fixedDelayString="${game.outbox-delay-ms:1000}") public void scheduled(){try{for(int i=0;i<10&&publishOne();i++){} }catch(RuntimeException e){LOG.warn("Outbox cycle deferred: {}",e.getClass().getSimpleName());}}
    @SuppressWarnings("unchecked") public boolean publishOne(){return tx.required(()->{
        var rows=jdbc.query("SELECT * FROM game_outbox WHERE published_at IS NULL AND next_attempt_at<=? ORDER BY occurred_at,event_id LIMIT 1 FOR UPDATE SKIP LOCKED",(r,n)->new Row(new Outgoing(r.getString("event_id"),r.getString("event_type"),r.getTimestamp("occurred_at").toInstant(),json.readValue(r.getString("data_json"),Map.class)),r.getInt("attempts")),Timestamp.from(clock.instant()));
        if(rows.isEmpty())return false;var row=rows.getFirst();
        try{publisher.publish(row.event());jdbc.update("UPDATE game_outbox SET published_at=? WHERE event_id=?",Timestamp.from(clock.instant()),row.event().eventId());}
        catch(Exception e){if(e instanceof InterruptedException)Thread.currentThread().interrupt();jdbc.update("UPDATE game_outbox SET attempts=attempts+1,next_attempt_at=? WHERE event_id=?",Timestamp.from(clock.instant().plusSeconds(Math.min(300,1L<<Math.min(row.attempts()+1,9)))),row.event().eventId());LOG.warn("Outbox event {} deferred: {}",row.event().eventId(),e.getClass().getSimpleName());}
        return true;
    });}
}
