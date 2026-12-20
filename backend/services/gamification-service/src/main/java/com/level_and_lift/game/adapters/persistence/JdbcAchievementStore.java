package com.level_and_lift.game.adapters.persistence;
import com.level_and_lift.game.core.Achievements.*;
import com.level_and_lift.game.ports.outbound.AchievementStore;
import org.springframework.jdbc.core.JdbcTemplate;
import java.sql.*;
import java.time.*;
import java.util.*;
public final class JdbcAchievementStore implements AchievementStore {
    private final JdbcTemplate jdbc;
    public JdbcAchievementStore(JdbcTemplate jdbc) { this.jdbc=jdbc; }
    public Map<Kind,Earned> earned(String user) {
        Map<Kind,Earned> result=new EnumMap<>(Kind.class);
        jdbc.query("SELECT * FROM game_achievements WHERE user_id=?",(org.springframework.jdbc.core.RowCallbackHandler) r->{
            Kind kind=Kind.valueOf(r.getString("code"));result.put(kind,new Earned(r.getString("id"),user,kind,r.getTimestamp("unlocked_at").toInstant(),r.getString("evidence")));
        },user);return result;
    }
    public void unlock(Earned a) { jdbc.update("INSERT INTO game_achievements(id,user_id,code,unlocked_at,evidence) VALUES(?,?,?,?,?) ON CONFLICT(user_id,code) DO NOTHING",a.id(),a.userId(),a.kind().name(),Timestamp.from(a.unlockedAt()),a.evidence()); }
    private LocalDate date(ResultSet r,String key)throws SQLException { var value=r.getDate(key);return value==null?null:value.toLocalDate(); }
    private Instant instant(ResultSet r,String key)throws SQLException { var value=r.getTimestamp(key);return value==null?null:value.toInstant(); }
    private Pause read(ResultSet r,int index)throws SQLException { return new Pause(r.getString("pause_id"),r.getString("user_id"),date(r,"start_date"),date(r,"end_date"),instant(r,"paused_at"),date(r,"resumed_on"),instant(r,"resumed_at")); }
    public Optional<Pause> pause(String user,String id) { return jdbc.query("SELECT * FROM game_achievement_pauses WHERE user_id=? AND pause_id=?",this::read,user,id).stream().findFirst(); }
    public void savePause(Pause p) { jdbc.update("INSERT INTO game_achievement_pauses(user_id,pause_id,start_date,end_date,paused_at,resumed_on,resumed_at) VALUES(?,?,?,?,?,?,?) ON CONFLICT(user_id,pause_id) DO UPDATE SET start_date=EXCLUDED.start_date,end_date=EXCLUDED.end_date,paused_at=EXCLUDED.paused_at,resumed_on=EXCLUDED.resumed_on,resumed_at=EXCLUDED.resumed_at",p.userId(),p.pauseId(),p.start(),p.end(),p.pausedAt()==null?null:Timestamp.from(p.pausedAt()),p.resumedOn(),p.resumedAt()==null?null:Timestamp.from(p.resumedAt())); }
    public List<Pause> pauses(String user) { return jdbc.query("SELECT * FROM game_achievement_pauses WHERE user_id=?",this::read,user); }
    public Optional<Mission> missionAfter(String user,Instant boundary) { return jdbc.query("SELECT quest_id,completed_at FROM game_rewards WHERE user_id=? AND migrated=FALSE AND completed_at>=? ORDER BY completed_at,quest_id LIMIT 1",(r,n)->new Mission(r.getString(1),r.getTimestamp(2).toInstant()),user,Timestamp.from(boundary)).stream().findFirst(); }
    public int missionCount(String user,boolean recordsOnly) { return jdbc.queryForObject("SELECT COUNT(*) FROM game_rewards WHERE user_id=? AND migrated=FALSE"+(recordsOnly?" AND personal_record=TRUE":""),Integer.class,user); }
}
