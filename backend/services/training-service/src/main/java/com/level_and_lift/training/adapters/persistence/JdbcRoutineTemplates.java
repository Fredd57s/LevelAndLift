package com.level_and_lift.training.adapters.persistence;

import com.level_and_lift.training.core.planning.RoutineTemplate;
import com.level_and_lift.training.ports.inbound.CreateQuestUseCase.Target;
import com.level_and_lift.training.ports.outbound.RoutineTemplateRepository;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Arrays;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;

@Component
public record JdbcRoutineTemplates(JdbcTemplate db, ObjectMapper json) implements RoutineTemplateRepository {
    @Override
    public List<RoutineTemplate> list(String owner) {
        return db.query("select * from routine_templates where owner_id=? order by title,id", this::read, owner);
    }

    @Override
    public Optional<RoutineTemplate> find(String owner, String id) {
        return db.query("select * from routine_templates where owner_id=? and id=?", this::read, owner, id)
            .stream().findFirst();
    }

    @Override
    public void insert(String owner, RoutineTemplate template) {
        db.update("insert into routine_templates(id,owner_id,title,exercises,version) values (?,?,?,?,?)",
            template.id(), owner, template.title(), json.writeValueAsString(template.exercises()), template.version());
    }

    @Override
    public boolean replace(String owner, RoutineTemplate template, long previousVersion) {
        return db.update("""
            update routine_templates set title=?,exercises=?,version=? where owner_id=? and id=? and version=?
            """, template.title(), json.writeValueAsString(template.exercises()), template.version(),
            owner, template.id(), previousVersion) == 1;
    }

    private RoutineTemplate read(ResultSet row, int index) throws SQLException {
        return new RoutineTemplate(row.getString("id"), row.getString("title"),
            Arrays.asList(json.readValue(row.getString("exercises"), Target[].class)), row.getLong("version"));
    }
}
