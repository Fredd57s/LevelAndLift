package com.level_and_lift.athleteprofile.adapters;

import com.level_and_lift.athleteprofile.domain.SportsProfile;
import com.level_and_lift.athleteprofile.ports.ProfileStore;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.core.type.TypeReference;
import java.sql.*;
import java.time.Instant;
import java.util.List;

public final class JdbcProfileStore implements ProfileStore {
    private final JdbcTemplate jdbc;
    private final TransactionTemplate transactions;
    private final ObjectMapper json = new ObjectMapper();
    public JdbcProfileStore(JdbcTemplate jdbc, TransactionTemplate transactions) { this.jdbc = jdbc; this.transactions = transactions; }
    @Override public SportsProfile find(String owner) {
        var rows = jdbc.query("SELECT * FROM athlete_sports_profiles WHERE owner_id = ?", this::map, owner);
        return rows.isEmpty() ? SportsProfile.empty(owner) : rows.getFirst();
    }
    @Override public SportsProfile save(SportsProfile draft) {
        return transactions.execute(status -> {
            jdbc.update("INSERT INTO athlete_sports_profiles(owner_id,version,available_days,equipment,shared_fields) VALUES (?,0,'[]','[]','[]') ON CONFLICT DO NOTHING", draft.ownerId());
            SportsProfile current = jdbc.queryForObject("SELECT * FROM athlete_sports_profiles WHERE owner_id = ? FOR UPDATE", this::map, draft.ownerId());
            if (current.version() != draft.version()) throw new ProfileConflict();
            Instant now = Instant.now();
            jdbc.update("UPDATE athlete_sports_profiles SET version = version + 1, goal = ?, experience = ?, available_days = ?, minutes_per_session = ?, equipment = ?, training_adaptations = ?, training_adaptation_notes = ?, shared_fields = ?, updated_at = ? WHERE owner_id = ?",
                draft.goal(), draft.experience(), json.writeValueAsString(draft.availableDays()), draft.minutesPerSession(),
                json.writeValueAsString(draft.equipment()), json.writeValueAsString(draft.trainingAdaptations()),
                draft.trainingAdaptationNotes(), json.writeValueAsString(draft.sharedFields()), Timestamp.from(now), draft.ownerId());
            return find(draft.ownerId());
        });
    }
    private SportsProfile map(ResultSet rs, int row) throws SQLException {
        Timestamp timestamp = rs.getTimestamp("updated_at");
        return new SportsProfile(rs.getString("owner_id"), rs.getLong("version"), rs.getString("goal"), rs.getString("experience"),
            json.readValue(rs.getString("available_days"), new TypeReference<List<Integer>>() {}), (Integer)rs.getObject("minutes_per_session"),
            json.readValue(rs.getString("equipment"), new TypeReference<List<String>>() {}),
            json.readValue(rs.getString("training_adaptations"), new TypeReference<List<String>>() {}),
            rs.getString("training_adaptation_notes"),
            json.readValue(rs.getString("shared_fields"), new TypeReference<List<String>>() {}),
            timestamp == null ? null : timestamp.toInstant());
    }
    public static final class ProfileConflict extends RuntimeException {}
}
