package com.level_and_lift.training.ports.outbound;

import com.level_and_lift.training.core.planning.TrainingPause;
import com.level_and_lift.training.core.routine_planner.RoutineQuest;
import java.time.LocalDate;
import java.util.List;

public interface TrainingEvents {
    void session(String type, RoutineQuest quest, boolean record);
    void pause(TrainingPause pause, LocalDate day, boolean resume, List<RoutineQuestRepositoryPort.Change> sessions);
}
