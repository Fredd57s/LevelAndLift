package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.core.planning.TrainingPause;
import com.level_and_lift.training.core.routine_planner.RoutineQuest;
import com.level_and_lift.training.ports.outbound.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.time.*;
import java.util.*;

@Component
public record Outbox(JdbcTemplate db, ObjectMapper json, Clock clock) implements TrainingEvents {
    public void session(String type,RoutineQuest q,boolean record) {
        Map<String,Object> data=new LinkedHashMap<>();
        data.put("userId",q.getOwnerId());
        data.put("questId",q.getQuestId());
        data.put("revision",db.queryForObject("select revision from routine_quests where id=?",Long.class,q.getQuestId()));
        data.put("title",q.getTitle());
        data.put("status",q.getStatus());
        data.put("scheduledDate",q.getScheduledDate());
        data.put("originalScheduledDate",q.getOriginalScheduledDate());
        if(type.equals("completed")) {
            data.put("completedAt",q.getCompletedAt());
            data.put("baseXp",q.getBaseXpReward());
            data.put("completionRate",q.calculateCompletionRate());
            data.put("isPersonalRecord",record);
            data.put("exercises",q.getExercises().stream().map(e -> Map.of("name",e.getName(),
                "sets",e.getCompletedSets(),"reps",e.getCompletedReps(),"weightKg",e.getCompletedWeightKg(),
                "targetSets",e.getTargetSets())).toList());
        }
        append(type,data);
    }

    public void pause(TrainingPause p,LocalDate day,boolean resume,List<RoutineQuestRepositoryPort.Change> sessions) {
        Map<String,Object> data=new LinkedHashMap<>();
        data.put("userId",p.ownerId());
        data.put("pauseId",p.id());
        data.put("sessions",sessions);
        if(resume) data.put("resumedOn",day);
        else {
            data.put("start",p.start());
            data.put("end",p.end());
            data.put("reason",p.reason());
        }
        append(resume?"resumed":"paused",data);
    }

    private void append(String action,Map<String,Object> data) {
        String id=UUID.randomUUID().toString(), type="training."+action;
        Instant time=clock.instant();
        String payload=json.writeValueAsString(Map.of("eventId",id,"eventType",type,"version",1,
            "occurredAt",time,"source","training-service","data",data));
        if (payload.getBytes(StandardCharsets.UTF_8).length > TrainingEventPublisher.MAX_BODY_BYTES) {
            throw new IllegalArgumentException("El cambio afecta demasiadas sesiones en una sola operación");
        }
        var timestamp=java.sql.Timestamp.from(time);
        db.update("""
            insert into training_outbox(event_id,event_type,occurred_at,payload,next_attempt_at)
            values (?,?,?,?,?)
            """,id,type,timestamp,payload,timestamp);
    }
}
