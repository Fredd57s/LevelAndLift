package com.level_and_lift.training.core.application;

import com.level_and_lift.training.core.routine_planner.CatalogExercise;
import com.level_and_lift.training.core.routine_planner.RoutineQuest;
import com.level_and_lift.training.ports.inbound.CreateQuestUseCase.Target;
import com.level_and_lift.training.ports.outbound.ExerciseCatalogPort;
import java.util.List;
import java.util.NoSuchElementException;

public record ExerciseTargets(ExerciseCatalogPort catalog) {
    List<Target> resolve(String owner, List<Target> targets) {
        if (targets == null || targets.isEmpty() || targets.size() > 50) {
            throw new IllegalArgumentException("Incluye entre 1 y 50 ejercicios");
        }
        return targets.stream().map(target -> resolve(owner, target)).toList();
    }

    private Target resolve(String owner, Target target) {
        if (target == null || target.sets() < 1 || target.sets() > 100 || target.reps() < 1 || target.reps() > 1000 ||
            !Double.isFinite(target.weightKg()) || target.weightKg() < 0 || target.weightKg() > 2000) {
            throw new IllegalArgumentException("Objetivos fuera de rango");
        }
        CatalogExercise choice;
        if (target.catalogId() == null) {
            String name = target.name();
            if (name == null || name.length() > 120 || name.indexOf(0) >= 0 || CatalogExercise.searchName(name).isBlank()) {
                throw new IllegalArgumentException("Nombre del ejercicio inválido");
            }
            choice = catalog.findOrSaveCustom(owner, name.strip());
        } else {
            if (target.catalogId().length() != 36) throw new IllegalArgumentException("Identificador de catálogo inválido");
            choice = catalog.findVisible(owner, target.catalogId())
                .orElseThrow(() -> new NoSuchElementException("Ejercicio no disponible en tu catálogo"));
        }
        return new Target(choice.name(), target.sets(), target.reps(), target.weightKg(), choice.id());
    }

    static String title(String title) {
        if (title == null || title.isBlank() || title.length() > 120) {
            throw new IllegalArgumentException("Nombre requerido, máximo 120 caracteres");
        }
        return title.trim();
    }

    static List<Target> from(RoutineQuest quest) {
        return quest.getExercises().stream().map(exercise -> new Target(exercise.getName(), exercise.getTargetSets(),
            exercise.getTargetReps(), exercise.getTargetWeightKg(), exercise.getCatalogId())).toList();
    }
}
