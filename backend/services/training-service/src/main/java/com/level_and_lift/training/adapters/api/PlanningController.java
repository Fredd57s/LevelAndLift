package com.level_and_lift.training.adapters.api;

import com.level_and_lift.training.ports.inbound.TrainingPlanningUseCase;
import org.springframework.web.bind.annotation.*;

@RestController @RequestMapping("/api/planning")
public class PlanningController {
    private final TrainingPlanningUseCase planning;
    public PlanningController(TrainingPlanningUseCase planning){this.planning=planning;}
    @PostMapping("/schedule") public Object schedule(@RequestAttribute("userId")String owner,@RequestBody TrainingPlanningUseCase.Schedule body){return planning.execute(owner,body);}
    @PostMapping("/copy-week") public Object copy(@RequestAttribute("userId")String owner,@RequestBody TrainingPlanningUseCase.CopyWeek body){return planning.execute(owner,body);}
    @PutMapping("/session") public Object change(@RequestAttribute("userId")String owner,@RequestBody TrainingPlanningUseCase.ChangeSession body){return planning.execute(owner,body);}
    @PostMapping("/pause") public Object pause(@RequestAttribute("userId")String owner,@RequestBody TrainingPlanningUseCase.Pause body){return planning.execute(owner,body);}
    @PostMapping("/resume") public Object resume(@RequestAttribute("userId")String owner){return planning.execute(owner,new TrainingPlanningUseCase.Resume());}
}
