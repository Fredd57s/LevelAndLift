package com.level_and_lift.training.adapters.api;

import com.level_and_lift.training.core.routine_planner.CatalogExercise;
import com.level_and_lift.training.ports.inbound.ExerciseCatalogQuery;
import java.util.List;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
public record ExerciseCatalogController(ExerciseCatalogQuery catalog) {
    @GetMapping("/api/exercises")
    List<CatalogExercise> search(@RequestAttribute("userId") String owner,
                                  @RequestParam(defaultValue = "") String q,
                                  @RequestParam(required = false) CatalogExercise.MuscleGroup muscleGroup,
                                  @RequestParam(required = false) CatalogExercise.Equipment equipment,
                                  @RequestParam(required = false) CatalogExercise.Type type,
                                  @RequestParam(defaultValue = "false") boolean publicOnly) {
        return catalog.search(owner, q, muscleGroup, equipment, type, publicOnly);
    }
}
