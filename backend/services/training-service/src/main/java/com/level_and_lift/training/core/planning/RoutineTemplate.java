package com.level_and_lift.training.core.planning;

import com.level_and_lift.training.ports.inbound.CreateQuestUseCase.Target;
import java.util.List;

public record RoutineTemplate(String id, String title, List<Target> exercises, long version) {
    public RoutineTemplate {
        exercises = List.copyOf(exercises);
    }
}
