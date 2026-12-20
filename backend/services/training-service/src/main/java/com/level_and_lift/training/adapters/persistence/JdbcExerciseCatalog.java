package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.core.routine_planner.CatalogExercise;
import com.level_and_lift.training.ports.outbound.ExerciseCatalogPort;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Component;

@Component
public record JdbcExerciseCatalog(JdbcTemplate db) implements ExerciseCatalogPort {
    private static final RowMapper<CatalogExercise> ROW = (rs, row) -> new CatalogExercise(
        rs.getString("id"), rs.getString("name"), CatalogExercise.MuscleGroup.valueOf(rs.getString("muscle_group")),
        CatalogExercise.Equipment.valueOf(rs.getString("equipment")), CatalogExercise.Type.valueOf(rs.getString("exercise_type")),
        rs.getString("owner_id") != null);

    @Override
    public List<CatalogExercise> search(String owner, String name, CatalogExercise.MuscleGroup muscleGroup,
                                        CatalogExercise.Equipment equipment, CatalogExercise.Type type, boolean publicOnly) {
        return db.query("""
            select * from exercise_catalog
            where (owner_id is null or (owner_id=? and not ?)) and position(? in search_name)>0
              and muscle_group=coalesce(?,muscle_group) and equipment=coalesce(?,equipment)
              and exercise_type=coalesce(?,exercise_type)
            order by search_name, case when owner_id is null then 0 else 1 end, id limit 50
            """, ROW, owner, publicOnly, name, code(muscleGroup), code(equipment), code(type));
    }

    private static String code(Enum<?> value) {
        return value == null ? null : value.name();
    }

    @Override
    public Optional<CatalogExercise> findVisible(String owner, String id) {
        return db.query("select * from exercise_catalog where id=? and (owner_id is null or owner_id=?)",
            ROW, id, owner).stream().findFirst();
    }

    @Override
    public CatalogExercise findOrSaveCustom(String owner, String name) {
        String key = CatalogExercise.searchName(name);
        // Planning holds the owner's write lock for this lookup and insertion.
        return db.query("select * from exercise_catalog where owner_id=? and search_name=?",
            ROW, owner, key).stream().findFirst().orElseGet(() -> {
                String id = UUID.randomUUID().toString();
                db.update("""
                    insert into exercise_catalog (id,owner_id,name,search_name,muscle_group,equipment,exercise_type)
                    values (?,?,?,?,'UNSPECIFIED','UNSPECIFIED','UNSPECIFIED')
                    """, id, owner, name, key);
                return new CatalogExercise(id, name, CatalogExercise.MuscleGroup.UNSPECIFIED,
                    CatalogExercise.Equipment.UNSPECIFIED, CatalogExercise.Type.UNSPECIFIED, true);
            });
    }
}
