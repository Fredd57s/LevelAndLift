package com.level_and_lift.training.core.application;

import com.level_and_lift.training.core.planning.RoutineTemplate;
import com.level_and_lift.training.ports.inbound.RoutineTemplates;
import com.level_and_lift.training.ports.outbound.RoutineQuestRepositoryPort;
import com.level_and_lift.training.ports.outbound.RoutineTemplateRepository;
import java.util.List;
import java.util.NoSuchElementException;
import java.util.UUID;

public record RoutineTemplateService(
    RoutineTemplateRepository templates, RoutineQuestRepositoryPort quests, ExerciseTargets targets
) implements RoutineTemplates {
    @Override
    public RoutineTemplate createTemplate(String owner, Draft draft) {
        String title = draft.title();
        var exercises = draft.exercises();
        if (draft.sourceQuestId() != null) {
            if (exercises != null) throw new IllegalArgumentException("Envía una misión de origen o los ejercicios");
            var quest = quests.find(owner, draft.sourceQuestId())
                .orElseThrow(() -> new NoSuchElementException("Misión no encontrada"));
            title = title == null ? quest.getTitle() : title;
            exercises = ExerciseTargets.from(quest);
        }
        var template = new RoutineTemplate(UUID.randomUUID().toString(), ExerciseTargets.title(title),
            targets.resolve(owner, exercises), 1);
        templates.insert(owner, template);
        return template;
    }

    @Override
    public List<RoutineTemplate> listTemplates(String owner) {
        return templates.list(owner);
    }

    @Override
    public RoutineTemplate getTemplate(String owner, String id) {
        return templates.find(owner, id).orElseThrow(() -> new NoSuchElementException("Plantilla no encontrada"));
    }

    @Override
    public RoutineTemplate editTemplate(String owner, String id, Update update) {
        var current = getTemplate(owner, id);
        requireVersion(current, update.version());
        String title = ExerciseTargets.title(update.title());
        var replacement = new RoutineTemplate(id, title, targets.resolve(owner, update.exercises()), current.version() + 1);
        if (!templates.replace(owner, replacement, current.version())) {
            throw new IllegalStateException("La plantilla cambió. Vuelve a cargarla.");
        }
        return replacement;
    }

    static void requireVersion(RoutineTemplate template, Long version) {
        if (version == null || version < 1) throw new IllegalArgumentException("Versión de plantilla requerida");
        if (template.version() != version) throw new IllegalStateException("La plantilla cambió. Vuelve a cargarla.");
    }
}
