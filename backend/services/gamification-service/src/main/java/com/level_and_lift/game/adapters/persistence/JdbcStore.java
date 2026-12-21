package com.level_and_lift.game.adapters.persistence;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.outbound.Store;
import org.springframework.jdbc.core.*;
import tools.jackson.databind.ObjectMapper;
import java.sql.*;
import java.time.*;
import java.util.*;
public class JdbcStore implements Store {
    private final JdbcTemplate jdbc;private final ObjectMapper json;
    public JdbcStore(JdbcTemplate jdbc,ObjectMapper json){this.jdbc=jdbc;this.json=json;}
    private LocalDate date(ResultSet r,String key)throws SQLException{var d=r.getDate(key);return d==null?null:d.toLocalDate();}
    private final RowMapper<Reservation> reservations=(r,n)->new Reservation(r.getString("quest_id"),r.getString("user_id"),r.getString("reservation_id"),r.getString("status"),r.getTimestamp("authorized_at").toInstant(),r.getTimestamp("updated_at").toInstant());
    public Optional<Player> player(String user,boolean lock){return jdbc.query("SELECT * FROM game_players WHERE user_id=?"+(lock?" FOR UPDATE":""),(r,n)->new Player(r.getString("user_id"),r.getInt("level"),r.getInt("xp"),r.getInt("hp"),Rank.valueOf(r.getString("rank")),r.getInt("total_personal_records"),r.getInt("streak_days"),date(r,"last_workout_date"),date(r,"last_recovery_date"),r.getLong("compliance_revision"),json.readValue(r.getString("compliance_json"),Compliance.class)),user).stream().findFirst();}
    public void initialize(String user){jdbc.update("INSERT INTO game_players(user_id,level,xp,hp,rank,total_personal_records,streak_days,compliance_revision,compliance_json) VALUES(?,1,0,100,'NOVICE',0,0,0,?) ON CONFLICT(user_id) DO NOTHING",user,json.writeValueAsString(Compliance.empty()));}
    public void save(Player p){jdbc.update("UPDATE game_players SET level=?,xp=?,hp=?,rank=?,total_personal_records=?,streak_days=?,last_workout_date=?,last_recovery_date=?,compliance_revision=?,compliance_json=? WHERE user_id=?",p.level(),p.xp(),p.hp(),p.rank().name(),p.totalPersonalRecords(),p.streakDays(),p.lastWorkoutDate(),p.lastRecoveryDate(),p.complianceRevision(),json.writeValueAsString(p.compliance()),p.userId());}
    public Optional<Reservation> reservation(String quest){return jdbc.query("SELECT * FROM game_reservations WHERE quest_id=?",reservations,quest).stream().findFirst();}
    public void saveReservation(Reservation r){int changed=jdbc.update("INSERT INTO game_reservations(quest_id,user_id,reservation_id,status,authorized_at,updated_at) VALUES(?,?,?,?,?,?) ON CONFLICT(quest_id) DO UPDATE SET status=EXCLUDED.status,authorized_at=EXCLUDED.authorized_at,updated_at=EXCLUDED.updated_at WHERE game_reservations.user_id=EXCLUDED.user_id",r.questId(),r.userId(),r.reservationId(),r.status(),Timestamp.from(r.authorizedAt()),Timestamp.from(r.updatedAt()));if(changed!=1)throw new com.level_and_lift.game.core.GameFailure(409,"Misión reservada por otro jugador");}
    public long pendingRewards(String user){return jdbc.queryForObject("SELECT COUNT(*) FROM game_reservations WHERE user_id=? AND status='AUTHORIZED'",Long.class,user);}
    public Optional<Reward> reward(String quest){return jdbc.query("SELECT quest_id,user_id,fingerprint FROM game_rewards WHERE quest_id=?",(r,n)->new Reward(r.getString(1),r.getString(2),r.getString(3)),quest).stream().findFirst();}
    public void reward(String user,Completion c,int awarded,boolean record){jdbc.update("INSERT INTO game_rewards(quest_id,user_id,fingerprint,base_xp,awarded_xp,personal_record,completed_at,revision) VALUES(?,?,?,?,?,?,?,?)",c.questId(),user,c.fingerprint(),c.baseXp(),awarded,record,Timestamp.from(c.completedAt()),c.revision());}
    public boolean missed(String user,LocalDate day){return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM game_missed_days WHERE user_id=? AND scheduled_date=?)",Boolean.class,user,day));}
    public void markMissed(String user,LocalDate day,boolean penalized){jdbc.update("INSERT INTO game_missed_days(user_id,scheduled_date,penalized) VALUES(?,?,?) ON CONFLICT(user_id,scheduled_date) DO NOTHING",user,day,penalized);}
    public Map<String,Double> records(String user){var values=new HashMap<String,Double>();jdbc.query("SELECT exercise,volume FROM game_records WHERE user_id=?",(RowCallbackHandler)r->values.put(r.getString(1),r.getDouble(2)),user);return values;}
    public void record(String user,String exercise,double volume){jdbc.update("INSERT INTO game_records(user_id,exercise,volume) VALUES(?,?,?) ON CONFLICT(user_id,exercise) DO UPDATE SET volume=GREATEST(game_records.volume,EXCLUDED.volume)",user,exercise,volume);}
    public Optional<String> processed(String id){return jdbc.query("SELECT fingerprint FROM game_inbox WHERE event_id=?",(r,n)->r.getString(1),id).stream().findFirst();}
    public void processed(Event e,Instant now){jdbc.update("INSERT INTO game_inbox(event_id,event_type,fingerprint,processed_at) VALUES(?,?,?,?)",e.eventId(),e.eventType(),e.fingerprint(),Timestamp.from(now));}
    public void emit(Outgoing e){jdbc.update("INSERT INTO game_outbox(event_id,event_type,data_json,occurred_at,next_attempt_at) VALUES(?,?,?,?,?) ON CONFLICT(event_id) DO NOTHING",e.eventId(),e.eventType(),json.writeValueAsString(e.data()),Timestamp.from(e.occurredAt()),Timestamp.from(e.occurredAt()));}
    public List<Reservation> pendingBefore(Instant time,int limit){return jdbc.query("SELECT * FROM game_reservations WHERE status='AUTHORIZED' AND updated_at<? ORDER BY updated_at LIMIT ?",reservations,Timestamp.from(time),limit);}
}
