package com.level_and_lift.training.adapters.persistence;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.NoSuchElementException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;
import com.level_and_lift.training.core.routine_planner.RoutineStatus;
import com.level_and_lift.training.core.routine_planner.Exercise;

@Component
public class TrainingReadModel {
    private final JdbcTemplate db;
    private final TrainingStore store;
    private final ObjectMapper json;

    public TrainingReadModel(JdbcTemplate db, TrainingStore store, ObjectMapper json) {
        this.db = db;
        this.store = store;
        this.json = json;
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Map<String, Object> projection(String id) {
        var key = db.query("select owner_id, revision from routine_quests where id=?",
            (rs, n) -> new Key(rs.getString(1), rs.getLong(2)), id).stream().findFirst()
            .orElseThrow(() -> new NoSuchElementException("Misión no encontrada"));
        var quest = store.find(key.owner(), id)
            .orElseThrow(() -> new NoSuchElementException("Misión no encontrada"));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("userId", key.owner());
        result.put("questId", id);
        result.put("revision", key.revision());
        result.put("scheduledDate", quest.getScheduledDate());
        result.put("originalScheduledDate", quest.getOriginalScheduledDate());
        result.put("status", quest.getStatus());
        result.put("title", quest.getTitle());
        result.put("completedAt", quest.getCompletedAt());
        result.put("completionRate", quest.calculateCompletionRate());
        result.put("exercises", quest.getExercises().stream().map(TrainingReadModel::exerciseSnapshot).toList());
        return result;
    }

    static Map<String, Object> exerciseSnapshot(Exercise exercise) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("name", exercise.getName());
        result.put("sets", exercise.getCompletedSets());
        result.put("reps", exercise.getCompletedReps());
        result.put("weightKg", exercise.getCompletedWeightKg());
        result.put("targetSets", exercise.getTargetSets());
        if (exercise.getCatalogId() != null) result.put("catalogId", exercise.getCatalogId());
        return result;
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Map<String, Object> settlement(String id) {
        var projection = projection(id);
        var status = projection.get("status");
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("userId", projection.get("userId"));
        result.put("questId", id);
        result.put("status", status);
        result.put("closureFinal", status == RoutineStatus.COMPLETED || status == RoutineStatus.CANCELLED);
        if (status == RoutineStatus.COMPLETED) {
            var event = db.query("""
                select payload from training_outbox
                where event_type='training.completed' and payload::jsonb #>> '{data,questId}'=?
                order by occurred_at desc limit 1
                """, (rs, n) -> rs.getString(1), id).stream().findFirst()
                .orElseThrow(() -> new NoSuchElementException("Evento de cierre no disponible"));
            result.put("completion", json.readTree(event));
        }
        return result;
    }

    private record Key(String owner, long revision) {}
}
