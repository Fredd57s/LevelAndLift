package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.ports.inbound.ListQuestsUseCase;
import com.level_and_lift.project.core.routine_planner.RoutineQuest;
import org.springframework.web.bind.annotation.*;
import java.util.List;
@RestController
@RequestMapping("/api/quests")
public class QuestListController {
    private final ListQuestsUseCase useCase;
    public QuestListController(ListQuestsUseCase useCase) { this.useCase=useCase; }
    @GetMapping public List<RoutineQuest> list(@RequestAttribute("userId") String userId) { return useCase.execute(userId); }
}
