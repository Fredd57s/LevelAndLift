package com.level_and_lift.training.ports.outbound;

import com.level_and_lift.training.core.routine_planner.CatalogExercise;
import java.util.List;
import java.util.Optional;

public interface ExerciseCatalogPort {
    List<CatalogExercise> search(String owner, String name, CatalogExercise.MuscleGroup muscleGroup,
                                 CatalogExercise.Equipment equipment, CatalogExercise.Type type, boolean publicOnly);

    Optional<CatalogExercise> findVisible(String owner, String id);

    CatalogExercise findOrSaveCustom(String owner, String name);
}
