package com.level_and_lift.training.adapters.api;

import com.level_and_lift.training.core.planning.RoutineTemplate;
import com.level_and_lift.training.ports.inbound.RoutineTemplates;
import com.level_and_lift.training.ports.inbound.TrainingPlanningUseCase;
import com.level_and_lift.training.ports.inbound.TrainingPlanningUseCase.Calendar;
import com.level_and_lift.training.ports.inbound.TrainingPlanningUseCase.ScheduleTemplate;
import java.time.LocalDate;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/routine-templates")
public record RoutineTemplateController(RoutineTemplates templates, TrainingPlanningUseCase planning) {
    record ScheduleRequest(String requestKey, Long version, List<LocalDate> dates, LocalDate start,
                           LocalDate end, List<Integer> weekdays, Integer intervalWeeks) {}

    @GetMapping
    List<RoutineTemplate> list(@RequestAttribute("userId") String owner) {
        return templates.listTemplates(owner);
    }

    @GetMapping("/{id}")
    RoutineTemplate get(@RequestAttribute("userId") String owner, @PathVariable String id) {
        return templates.getTemplate(owner, id);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    RoutineTemplate create(@RequestAttribute("userId") String owner, @RequestBody RoutineTemplates.Draft body) {
        return templates.createTemplate(owner, body);
    }

    @PutMapping("/{id}")
    RoutineTemplate update(@RequestAttribute("userId") String owner, @PathVariable String id,
                           @RequestBody RoutineTemplates.Update body) {
        return templates.editTemplate(owner, id, body);
    }

    @PostMapping("/{id}/schedule")
    Object schedule(@RequestAttribute("userId") String owner, @PathVariable String id, @RequestBody ScheduleRequest body) {
        return planning.execute(owner, new ScheduleTemplate(id, body.version(), body.requestKey(),
            new Calendar(body.dates(), body.start(), body.end(), body.weekdays(), body.intervalWeeks())));
    }
}
