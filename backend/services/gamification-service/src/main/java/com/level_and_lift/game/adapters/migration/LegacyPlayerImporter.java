package com.level_and_lift.game.adapters.migration;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.outbound.*;
import org.springframework.jdbc.core.JdbcTemplate;
import java.sql.*;
import java.time.*;
import java.util.*;
public class LegacyPlayerImporter {
    public record Result(int players,int rewards,int reviewedDays){}
    private final Store store;private final Transactions tx;private final JdbcTemplate target;private final Clock clock;
    public LegacyPlayerImporter(Store store,Transactions tx,JdbcTemplate target,Clock clock){this.store=store;this.tx=tx;this.target=target;this.clock=clock;}
    private LocalDate date(ResultSet rows,String key)throws SQLException{var d=rows.getDate(key);return d==null?null:d.toLocalDate();}
    public Result importFrom(Connection source)throws SQLException{
        source.setReadOnly(true);source.setAutoCommit(false);source.setTransactionIsolation(Connection.TRANSACTION_REPEATABLE_READ);
        try{return tx.required(()->{
            int players=0,rewards=0,days=0;
            try{
                try(var statement=source.prepareStatement("SELECT * FROM players ORDER BY id")){
                    statement.setFetchSize(500);try(var rows=statement.executeQuery()){while(rows.next()){
                        String id=rows.getString("id");Model.uuid(id);String rank=rows.getString("rank");
                        var p=new Player(id,rows.getInt("player_level"),rows.getInt("current_xp"),rows.getInt("current_hp"),rank==null?Rank.NOVICE:Rank.valueOf(rank),rows.getInt("total_personal_records"),rows.getInt("streak_days"),date(rows,"last_workout_date"),date(rows,"last_recovery_date"),0,Compliance.empty());
                        var existing=store.player(id,true);if(existing.isPresent()&&!existing.get().equals(p))throw GameFailure.conflict("Importación detenida: perfil destino difiere del origen");
                        if(existing.isEmpty()){store.initialize(id);store.save(p);}players++;
                    }}
                }
                var checkedDays=new HashSet<String>();
                try(var statement=source.prepareStatement("SELECT * FROM routine_quests ORDER BY id")){
                    statement.setFetchSize(500);try(var rows=statement.executeQuery()){while(rows.next()){
                        String user=rows.getString("owner_id"),quest=rows.getString("id");if(user==null)throw GameFailure.conflict("Misión histórica sin propietario");Model.uuid(user);Model.uuid(quest);
                        if(store.player(user,false).isEmpty())throw GameFailure.conflict("Misión sin jugador importado");
                        LocalDate day=date(rows,"scheduled_date");String status=rows.getString("status");
                        if(rows.getBoolean("inactivity_reviewed")&&day!=null){String key=user+":"+day;if(checkedDays.add(key)){store.markMissed(user,day,false);days++;}}
                        if("COMPLETED".equals(status)){
                            int base=rows.getInt("base_xp");var previous=store.reward(quest);if(previous.isPresent()&&!previous.get().userId().equals(user))throw GameFailure.conflict("Misión importada con otro propietario");
                            target.update("INSERT INTO game_rewards(quest_id,user_id,fingerprint,base_xp,awarded_xp,personal_record,completed_at,revision,migrated) VALUES(?,?,NULL,?,0,FALSE,?,0,TRUE) ON CONFLICT(quest_id) DO NOTHING",quest,user,base,rows.getTimestamp("completed_at"));rewards++;
                            try(var exercises=source.prepareStatement("SELECT exercise_name,completed_sets,completed_reps,completed_weight_kg FROM quest_exercises WHERE quest_id=?")){
                                exercises.setString(1,quest);try(var xs=exercises.executeQuery()){while(xs.next()){var e=new Exercise(xs.getString(1),xs.getInt(2),xs.getInt(3),xs.getDouble(4),true);store.record(user,e.key(),e.volume());}}
                            }
                        }
                    }}
                }
            }catch(SQLException e){throw new IllegalStateException("No se pudo leer el esquema legacy esperado",e);}
            target.update("INSERT INTO game_import_runs(id,completed_at,player_count,reward_count,reviewed_day_count) VALUES(?,?,?,?,?)",UUID.randomUUID().toString(),Timestamp.from(clock.instant()),players,rewards,days);
            return new Result(players,rewards,days);
        });}finally{source.rollback();}
    }
}
