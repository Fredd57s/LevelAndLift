package com.level_and_lift.game.core;

import java.time.*;
import java.util.*;

/** Catalogue and verifiable pause rules, independent of HTTP, JDBC and RabbitMQ. */
public final class Achievements {
    private Achievements() {}
    public enum Kind {
        FIRST_MISSION("Primera misión", "Tu primer paso", "Completar una misión y confirmar su liquidación en Gamificación.", 1),
        FIRST_RECORD("Primer récord", "Supera tu marca", "Mejorar una marca previa válida; la primera referencia de un ejercicio no es un récord.", 1),
        CONSISTENCY_7("Constancia", "Siete días de cumplimiento", "Alcanzar una racha de siete días de entrenamiento cumplidos, confirmada por Progreso. Descansos, pausas y cancelaciones son neutros.", 7),
        COMEBACK("De vuelta", "Retoma tu camino", "Completar una misión después de una pausa de al menos un día de calendario, reanudada o finalizada, en America/Guayaquil.", 1);
        public final String title, description, condition;
        public final int target;
        Kind(String title, String description, String condition, int target) { this.title=title;this.description=description;this.condition=condition;this.target=target; }
    }
    public record Earned(String id, String userId, Kind kind, Instant unlockedAt, String evidence) {}
    public record Badge(String id, String code, String title, String description, String condition,
                        boolean unlocked, Instant unlockedAt, LocalDate unlockedOn, int current, int target) {}
    public record Summary(int unlocked, int total, int percentage, String timeZone, List<Badge> achievements) {}
    public record Mission(String questId, Instant completedAt) {}
    public record PauseChange(String pauseId, LocalDate start, LocalDate end, LocalDate resumedOn) {
        public PauseChange { Model.uuid(pauseId); }
    }
    public record Pause(String pauseId, String userId, LocalDate start, LocalDate end, Instant pausedAt,
                        LocalDate resumedOn, Instant resumedAt) {
        public Pause merge(PauseChange change, Instant occurredAt, boolean resume) {
            if (resume) {
                if (resumedAt != null && (!resumedAt.equals(occurredAt) || !resumedOn.equals(change.resumedOn()))) throw GameFailure.conflict("Pausa reanudada con datos distintos");
                if (start != null && (change.resumedOn().isBefore(start) || occurredAt.isBefore(pausedAt))) throw new GameFailure(400,"Reanudación anterior a la pausa");
                return new Pause(pauseId,userId,start,end,pausedAt,change.resumedOn(),occurredAt);
            }
            if (pausedAt != null && (!pausedAt.equals(occurredAt) || !start.equals(change.start()) || !Objects.equals(end,change.end()))) throw GameFailure.conflict("Pausa reutilizada con datos distintos");
            if (resumedOn != null && (resumedOn.isBefore(change.start()) || resumedAt.isBefore(occurredAt))) throw new GameFailure(400,"Reanudación anterior a la pausa");
            return new Pause(pauseId,userId,change.start(),change.end(),occurredAt,resumedOn,resumedAt);
        }
        /** Earliest eligible completion. End dates are inclusive; same-day manual toggles do not qualify. */
        public Optional<Instant> returnFrom() {
            if (start == null) return Optional.empty();
            if (resumedAt != null) return resumedOn.isAfter(start) ? Optional.of(resumedAt) : Optional.empty();
            if (end == null) return Optional.empty();
            Instant boundary=end.plusDays(1).atStartOfDay(Model.ZONE).toInstant();
            return Optional.of(boundary.isAfter(pausedAt) ? boundary : pausedAt);
        }
    }
}
