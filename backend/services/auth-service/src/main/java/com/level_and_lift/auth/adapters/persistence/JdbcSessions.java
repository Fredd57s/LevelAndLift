package com.level_and_lift.auth.adapters.persistence;
import com.level_and_lift.auth.core.Session;
import com.level_and_lift.auth.ports.outbound.Sessions;
import org.springframework.jdbc.core.JdbcTemplate;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.Optional;
public class JdbcSessions implements Sessions {
    private final JdbcTemplate jdbc;
    public JdbcSessions(JdbcTemplate jdbc) { this.jdbc=jdbc; }
    public void insert(Session s) { jdbc.update("INSERT INTO auth_sessions(token_hash,user_id,created_at,expires_at) VALUES(?,?,?,?)",s.tokenHash(),s.userId(),Timestamp.from(s.createdAt()),Timestamp.from(s.expiresAt())); }
    public Optional<Session> byHash(String hash) {
        return jdbc.query("SELECT token_hash,user_id,created_at,expires_at,revoked_at FROM auth_sessions WHERE token_hash=?",(rs,n) -> {
            var revoked=rs.getTimestamp(5);
            return new Session(rs.getString(1),rs.getString(2),rs.getTimestamp(3).toInstant(),rs.getTimestamp(4).toInstant(),revoked==null?null:revoked.toInstant());
        },hash).stream().findFirst();
    }
    public boolean revoke(String hash,Instant now) { return jdbc.update("UPDATE auth_sessions SET revoked_at=? WHERE token_hash=? AND revoked_at IS NULL AND expires_at>?",Timestamp.from(now),hash,Timestamp.from(now))==1; }
}
