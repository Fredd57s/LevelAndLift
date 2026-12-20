package com.level_and_lift.training.core.application;

import com.level_and_lift.training.core.routine_planner.CatalogExercise;
import com.level_and_lift.training.ports.inbound.ExerciseCatalogQuery;
import com.level_and_lift.training.ports.outbound.ExerciseCatalogPort;
import java.util.List;

public record ExerciseCatalogService(ExerciseCatalogPort catalog) implements ExerciseCatalogQuery {
    @Override
    public List<CatalogExercise> search(String owner, String query, CatalogExercise.MuscleGroup muscleGroup,
                                        CatalogExercise.Equipment equipment, CatalogExercise.Type type, boolean publicOnly) {
        if (query.length() > 120 || query.indexOf(0) >= 0) {
            throw new IllegalArgumentException("Búsqueda inválida");
        }
        return catalog.search(owner, CatalogExercise.searchName(query), muscleGroup, equipment, type, publicOnly);
    }
}
