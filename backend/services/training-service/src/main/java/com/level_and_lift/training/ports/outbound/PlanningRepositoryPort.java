package com.level_and_lift.training.ports.outbound;

import com.level_and_lift.training.core.planning.*;
import java.util.*;

public interface PlanningRepositoryPort {
    Optional<TrainingPlan> findPlan(String owner, String requestKey);
    void savePlan(TrainingPlan plan);
    List<TrainingPause> pauses(String owner);
    void savePause(TrainingPause pause);
}
