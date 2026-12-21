package com.level_and_lift.training.ports.outbound;

import com.level_and_lift.training.core.routine_planner.RoutineQuest;
import java.util.Optional;

public interface RoutineQuestRepositoryPort {
    void lock(String owner);
    Optional<RoutineQuest> find(String owner,String id);
    void save(RoutineQuest quest);
    void saveNewSessions(java.util.List<RoutineQuest> sessions);
    java.util.List<RoutineQuest> findByOwnerId(String owner);
    record Change(String questId,long revision,java.time.LocalDate scheduledDate,String status) {}
    java.util.List<Change> updatePause(String owner,java.time.LocalDate start,java.time.LocalDate end,boolean resume);
}
