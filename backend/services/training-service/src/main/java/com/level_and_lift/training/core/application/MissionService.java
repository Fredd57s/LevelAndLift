package com.level_and_lift.training.core.application;

import com.level_and_lift.training.core.routine_planner.*;
import com.level_and_lift.training.core.progression.PersonalRecordDetector;
import com.level_and_lift.training.ports.outbound.*;
import java.time.*;
import java.util.*;

public record MissionService(RoutineQuestRepositoryPort quests,TrainingEvents events,Clock clock) {
    public RoutineQuest editable(String owner,String id) {
        if(id==null || id.isBlank()) throw new IllegalArgumentException("Falta la misión");
        var q=quests.find(owner,id).orElseThrow(() -> new NoSuchElementException("Misión no encontrada"));
        if(q.isExcused() || q.getStatus()==RoutineStatus.COMPLETED)
            throw new IllegalStateException("Misión pausada, cancelada o ya completada");
        if(q.getScheduledDate()!=null && q.getScheduledDate().isAfter(LocalDate.now(clock)))
            throw new IllegalStateException("La misión pertenece a una fecha futura");
        return q;
    }

    public void record(String owner,String id,String exercise,int sets,int reps,double weight) {
        var q=editable(owner,id);
        if(sets>100 || reps>1000 || weight>2000) throw new IllegalArgumentException("Registro fuera de rango");
        var target=q.getExercises().stream().filter(e->e.getId().equals(exercise)).findFirst()
            .orElseThrow(()->new NoSuchElementException("Ejercicio no encontrado"));
        target.registerExecution(sets,reps,weight);
        q.setStatus(RoutineStatus.IN_PROGRESS);
        quests.save(q);
    }

    public RoutineQuest eligible(String owner,String id) {
        var q=editable(owner,id);
        if(q.calculateCompletionRate()<0.8) throw new IllegalStateException("Completa al menos el 80 % de los ejercicios");
        return q;
    }

    public void complete(RoutineQuest q) {
        var history=quests.findByOwnerId(q.getOwnerId()).stream()
            .filter(h->h.getStatus()==RoutineStatus.COMPLETED).toList();
        boolean record=new PersonalRecordDetector().isRecord(q,history);
        q.setStatus(RoutineStatus.COMPLETED);
        q.setCompletedAt(clock.instant());
        quests.save(q);
        events.session("completed",q,record);
    }
}
