package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.core.planning.*;
import com.level_and_lift.training.core.routine_planner.*;
import com.level_and_lift.training.ports.outbound.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.time.*;
import java.util.*;
import java.sql.*;

@Repository
public class TrainingStore implements RoutineQuestRepositoryPort, PlanningRepositoryPort {
    private final JdbcTemplate db;
    public TrainingStore(JdbcTemplate db) { this.db=db; }

    public void lock(String owner) {
        db.update("insert into training_locks(owner_id) values (?) on conflict do nothing",owner);
        db.queryForObject("select owner_id from training_locks where owner_id=? for update",String.class,owner);
    }

    public Optional<TrainingPlan> findPlan(String owner,String key) {
        return db.query("select * from training_plans where owner_id=? and request_key=?", (r,i) ->
            new TrainingPlan(r.getString("id"),owner,key,r.getString("fingerprint"),
                r.getObject("start_date",LocalDate.class),r.getObject("end_date",LocalDate.class),
                r.getInt("interval_weeks"),r.getString("weekdays")),owner,key).stream().findFirst();
    }

    public void savePlan(TrainingPlan p) {
        db.update("insert into training_plans values (?,?,?,?,?,?,?,?)",p.id(),p.ownerId(),p.requestKey(),
            p.fingerprint(),p.start(),p.end(),p.intervalWeeks(),p.weekdays());
    }

    public List<TrainingPause> pauses(String owner) {
        return db.query("select * from training_pauses where owner_id=? order by start_date",(r,i) ->
            new TrainingPause(r.getString("id"),owner,r.getObject("start_date",LocalDate.class),
                r.getObject("end_date",LocalDate.class),r.getString("reason")),owner);
    }

    public void savePause(TrainingPause p) {
        if(db.update("update training_pauses set end_date=? where id=? and owner_id=?",p.end(),p.id(),p.ownerId())==0)
            db.update("insert into training_pauses values (?,?,?,?,?)",p.id(),p.ownerId(),p.start(),p.end(),p.reason());
    }

    // Only project affected calendar rows. Never hydrate the exercise history for a pause.
    public List<Change> updatePause(String owner,LocalDate start,LocalDate end,boolean resume) {
        String where=" where owner_id=? and scheduled_date between ? and ? and "+
            (resume?"status='PAUSED'":"coalesce(status,'PENDING') not in ('CANCELLED','COMPLETED','PAUSED')");
        Object[] args={owner,start,end==null?LocalDate.of(9999,12,31):end};
        String status=resume ? "coalesce(previous_status,case when exists (select 1 from quest_exercises e "+
            "where e.quest_id=routine_quests.id and e.completed_sets>0) then 'IN_PROGRESS' else 'PENDING' end)" : "'PAUSED'";
        var affected=db.query("select id,revision,scheduled_date,"+status+" from routine_quests"+where+
            " order by scheduled_date,id",(r,i)->new Change(r.getString(1),r.getLong(2)+1,
                r.getObject(3,LocalDate.class),r.getString(4)),args);
        db.update("update routine_quests set revision=revision+1,status="+status+
            ",previous_status="+(resume?"null":"status")+where,args);
        return affected;
    }

    public Optional<RoutineQuest> find(String owner,String id) {
        return read(" and q.id=?",owner,id).stream().findFirst();
    }

    public List<RoutineQuest> findByOwnerId(String owner) { return read("",owner); }

    private List<RoutineQuest> read(String filter,Object... args) {
        return db.query("""
            select q.*,e.* from routine_quests q left join quest_exercises e on q.id=e.quest_id
            where q.owner_id=?
            """+filter+" order by q.scheduled_date,q.id,e.exercise_order",r -> {
            Map<String,RoutineQuest> rows=new LinkedHashMap<>();
            while(r.next()) {
                String id=r.getString("id");
                var q=rows.get(id);
                if(q==null) {
                    q=new RoutineQuest(id,r.getString("name"),new ArrayList<>(),r.getInt("base_xp"));
                    q.setOwnerId(r.getString("owner_id"));
                    q.setPlanId(r.getString("plan_id"));
                    q.setScheduledDate(r.getObject("scheduled_date",LocalDate.class));
                    q.setOriginalScheduledDate(r.getObject("original_scheduled_date",LocalDate.class));
                    q.setInactivityReviewed(r.getBoolean("inactivity_reviewed"));
                    Timestamp done=r.getTimestamp("completed_at");
                    if(done!=null) q.setCompletedAt(done.toInstant());
                    if(r.getString("status")!=null) q.setStatus(RoutineStatus.valueOf(r.getString("status")));
                    rows.put(id,q);
                }
                if(r.getString("exercise_id")!=null) {
                    var e=new Exercise(r.getString("exercise_id"),r.getString("exercise_name"),
                        r.getInt("target_sets"),r.getInt("target_reps"),r.getDouble("target_weight_kg"),r.getString("catalog_id"));
                    e.registerExecution(r.getInt("completed_sets"),r.getInt("completed_reps"),r.getDouble("completed_weight_kg"));
                    q.getExercises().add(e);
                }
            }
            return new ArrayList<>(rows.values());
        },args);
    }

    public void saveNewSessions(List<RoutineQuest> sessions) {
        if(sessions.isEmpty()) return;
        db.batchUpdate("""
            insert into routine_quests(id,owner_id,plan_id,name,base_xp,status,scheduled_date,original_scheduled_date,revision)
            values (?,?,?,?,?,?,?,?,1)
            """,sessions.stream().map(q -> new Object[]{q.getQuestId(),q.getOwnerId(),q.getPlanId(),q.getTitle(),
                q.getBaseXpReward(),q.getStatus().name(),q.getScheduledDate(),q.getOriginalScheduledDate()}).toList());
        exercises(sessions);
    }

    private void exercises(List<RoutineQuest> sessions) {
        List<Object[]> rows=new ArrayList<>();
        for(var q:sessions) {
            int index=0;
            for(var e:q.getExercises()) rows.add(new Object[]{q.getQuestId(),index++,e.getId(),e.getName(),
                e.getTargetSets(),e.getTargetReps(),e.getTargetWeightKg(),e.getCompletedSets(),e.getCompletedReps(),e.getCompletedWeightKg(),e.getCatalogId()});
        }
        if(!rows.isEmpty()) db.batchUpdate("insert into quest_exercises (quest_id,exercise_order,exercise_id,exercise_name,"+
            "target_sets,target_reps,target_weight_kg,completed_sets,completed_reps,completed_weight_kg,catalog_id) values (?,?,?,?,?,?,?,?,?,?,?)",rows);
    }

    public void save(RoutineQuest q) {
        int count=db.update("""
            update routine_quests set name=?,status=?,scheduled_date=?,original_scheduled_date=?,completed_at=?,
            revision=revision+1 where id=? and owner_id=?
            """,q.getTitle(),q.getStatus().name(),q.getScheduledDate(),q.getOriginalScheduledDate(),
            q.getCompletedAt()==null?null:Timestamp.from(q.getCompletedAt()),q.getQuestId(),q.getOwnerId());
        if(count!=1) throw new NoSuchElementException("Sesión no encontrada");
        db.update("delete from quest_exercises where quest_id=?",q.getQuestId());
        exercises(List.of(q));
    }
}
