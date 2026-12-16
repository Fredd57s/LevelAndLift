package com.level_and_lift.project.ports.outbound;

import com.level_and_lift.project.core.routine_planner.RoutineQuest;
import java.util.Optional;

public interface RoutineQuestRepositoryPort {
    Optional<RoutineQuest> findById(String questId);
    void save(RoutineQuest quest);
    default void saveNewSessions(java.util.List<RoutineQuest> sessions){sessions.forEach(this::save);}
    default java.util.List<RoutineQuest> findByOwnerId(String ownerId) { return findAll().stream().filter(q -> ownerId.equals(q.getOwnerId())).toList(); }
    default java.util.List<RoutineQuest> findAll() { return java.util.List.of(); }
}
