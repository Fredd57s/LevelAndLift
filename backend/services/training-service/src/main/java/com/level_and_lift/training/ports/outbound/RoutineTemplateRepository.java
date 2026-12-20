package com.level_and_lift.training.ports.outbound;

import com.level_and_lift.training.core.planning.RoutineTemplate;
import java.util.List;
import java.util.Optional;

public interface RoutineTemplateRepository {
    List<RoutineTemplate> list(String owner);
    Optional<RoutineTemplate> find(String owner, String id);
    void insert(String owner, RoutineTemplate template);
    boolean replace(String owner, RoutineTemplate template, long previousVersion);
}
