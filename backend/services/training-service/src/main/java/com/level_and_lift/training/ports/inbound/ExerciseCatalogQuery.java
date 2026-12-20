package com.level_and_lift.training.ports.inbound;

import com.level_and_lift.training.core.routine_planner.CatalogExercise;
import java.util.List;

public interface ExerciseCatalogQuery {
    List<CatalogExercise> search(String owner, String query, CatalogExercise.MuscleGroup muscleGroup,
                                 CatalogExercise.Equipment equipment, CatalogExercise.Type type, boolean publicOnly);
}
