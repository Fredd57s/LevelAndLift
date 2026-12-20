package com.level_and_lift.training.adapters.api;

import org.springframework.web.bind.annotation.*;
import org.springframework.jdbc.core.JdbcTemplate;
import java.util.Map;

@RestController
public record HealthController(JdbcTemplate db) {
    @GetMapping("/health")
    Map<String,String> health() {
        db.queryForList("select id from routine_quests where false");
        db.queryForList("select event_id, attempts, next_attempt_at, last_error from training_outbox where false");
        db.queryForList("select owner_id from athlete_sports_profiles where false");
        db.queryForList("select id from exercise_catalog where false");
        db.queryForList("select catalog_id from quest_exercises where false");
        db.queryForList("select id from routine_templates where false");
        return Map.of("status","UP");
    }
}
