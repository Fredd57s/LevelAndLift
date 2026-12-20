package com.level_and_lift.training.ports.inbound;

import com.level_and_lift.training.core.planning.RoutineTemplate;
import com.level_and_lift.training.ports.inbound.CreateQuestUseCase.Target;
import java.util.List;

public interface RoutineTemplates {
    record Draft(String title, List<Target> exercises, String sourceQuestId) {}
    record Update(String title, List<Target> exercises, Long version) {}

    RoutineTemplate createTemplate(String owner, Draft draft);
    List<RoutineTemplate> listTemplates(String owner);
    RoutineTemplate getTemplate(String owner, String id);
    RoutineTemplate editTemplate(String owner, String id, Update update);
}
