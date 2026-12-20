package com.level_and_lift.training.core.application;

import com.level_and_lift.training.core.planning.*;
import com.level_and_lift.training.core.routine_planner.*;
import com.level_and_lift.training.ports.inbound.*;
import com.level_and_lift.training.ports.outbound.*;
import java.time.*;
import java.time.temporal.ChronoUnit;
import java.time.temporal.TemporalAdjusters;
import java.util.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

public class TrainingPlanningService implements TrainingPlanningUseCase {
    private final RoutineQuestRepositoryPort quests;
    private final PlanningRepositoryPort plans;
    private final Clock clock;
    private final TrainingEvents events;
    private final ExerciseTargets targets;
    private final RoutineTemplateService templates;
    public TrainingPlanningService(RoutineQuestRepositoryPort quests, PlanningRepositoryPort plans, Clock clock,
                                   TrainingEvents events, ExerciseTargets targets, RoutineTemplateService templates) {
        this.events=events;
        this.targets=targets;
        this.templates=templates;
        this.quests=quests;this.plans=plans;this.clock=clock;
    }
    public Object execute(String owner, Command command) {
        if(owner==null || owner.isBlank())throw new IllegalArgumentException("Usuario requerido");
        return switch(command) {
            case Schedule s -> schedule(owner,s);
            case ScheduleTemplate s -> scheduleTemplate(owner,s);
            case CopyWeek c -> copyWeek(owner,c);
            case ChangeSession c -> change(owner,c);
            case Pause p -> pause(owner,p);
            case Resume r -> resume(owner);
        };
    }
    private LocalDate today(){return LocalDate.now(clock);}
    private void date(LocalDate d) {
        if(d==null || d.isBefore(today()) || d.isAfter(today().plusYears(1)))
            throw new IllegalArgumentException("Selecciona una fecha entre hoy y dentro de un año");
    }
    private List<Exercise> exercises(List<CreateQuestUseCase.Target> targets) {
        return targets.stream().map(t -> new Exercise(
            UUID.randomUUID().toString(), t.name(), t.sets(), t.reps(), t.weightKg(), t.catalogId())).toList();
    }
    private String fingerprint(Object value) {
        try {return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.toString().getBytes(StandardCharsets.UTF_8)));}
        catch(java.security.NoSuchAlgorithmException e){throw new IllegalStateException(e);}
    }
    private TrainingPlan existing(String owner,String key,String fingerprint) {
        if(key==null || key.isBlank() || key.length()>100)throw new IllegalArgumentException("Identificador de solicitud requerido");
        var old=plans.findPlan(owner,key).orElse(null);
        if(old!=null && !old.fingerprint().equals(fingerprint))throw new IllegalStateException("La solicitud ya se utilizó con otros datos");
        return old;
    }
    private List<RoutineQuest> sessions(String owner,String id) {
        return quests.findByOwnerId(owner).stream().filter(q -> id.equals(q.getPlanId())).toList();
    }
    private List<RoutineQuest> schedule(String owner,Schedule s) {
        String hash=fingerprint(s);var old=existing(owner,s.requestKey(),hash);
        if(old!=null)return sessions(owner,old.id());
        return scheduleNew(owner, s, hash);
    }

    private List<RoutineQuest> scheduleTemplate(String owner, ScheduleTemplate request) {
        String hash = fingerprint(request);
        var previous = existing(owner, request.requestKey(), hash);
        if (previous != null) return sessions(owner, previous.id());
        var template = templates.getTemplate(owner, request.templateId());
        RoutineTemplateService.requireVersion(template, request.version());
        var calendar = request.calendar();
        return scheduleNew(owner, new Schedule(request.requestKey(), template.title(), template.exercises(),
            calendar.dates(), calendar.start(), calendar.end(), calendar.weekdays(), calendar.intervalWeeks()), hash);
    }

    private List<RoutineQuest> scheduleNew(String owner, Schedule s, String hash) {
        ExerciseTargets.title(s.title());
        var dates=new TreeSet<LocalDate>();
        if(s.dates()!=null && !s.dates().isEmpty()) {
            if(s.dates().size()>366 || s.dates().stream().anyMatch(Objects::isNull))throw new IllegalArgumentException("Fechas inválidas");
            dates.addAll(s.dates());
        } else {
            date(s.start());date(s.end());
            if(s.end().isBefore(s.start()) || s.intervalWeeks()<1 || s.intervalWeeks()>52 ||
               s.weekdays()==null || s.weekdays().size()>7 || s.weekdays().isEmpty() || s.weekdays().stream().anyMatch(d -> d==null || d<1 || d>7))
                throw new IllegalArgumentException("Repetición inválida");
            var monday=s.start().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
            for(var d=s.start();!d.isAfter(s.end());d=d.plusDays(1)) {
                long week=ChronoUnit.WEEKS.between(monday,d.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)));
                if(week%s.intervalWeeks()==0 && s.weekdays().contains(d.getDayOfWeek().getValue()))dates.add(d);
            }
        }
        if(dates.isEmpty())throw new IllegalArgumentException("No hay sesiones en el periodo seleccionado");
        dates.forEach(this::date);
        var resolved = targets.resolve(owner, s.exercises());
        var plan=new TrainingPlan(UUID.randomUUID().toString(),owner,s.requestKey(),hash,dates.first(),dates.last(),
            s.intervalWeeks(),s.weekdays()==null?"":s.weekdays().toString());
        plans.savePlan(plan);
        var pauses=plans.pauses(owner);
        var sessions=dates.stream().map(d -> create(owner,plan.id(),s.title(),resolved,d,pauses)).toList();
        quests.saveNewSessions(sessions);
        sessions.forEach(q -> events.session("scheduled",q,false));
        return sessions;
    }
    private RoutineQuest create(String owner,String plan,String title,List<CreateQuestUseCase.Target> targets,LocalDate day,List<TrainingPause> pauses) {
        var q=new RoutineQuest(UUID.randomUUID().toString(),title.trim(),exercises(targets),1000);
        q.setOwnerId(owner);q.setPlanId(plan);q.setScheduledDate(day);q.setOriginalScheduledDate(day);
        if(pauses.stream().anyMatch(p -> p.covers(day)))q.setStatus(RoutineStatus.PAUSED);
        return q;
    }
    private List<RoutineQuest> copyWeek(String owner,CopyWeek c) {
        String hash=fingerprint(c);var old=existing(owner,c.requestKey(),hash);
        if(old!=null)return sessions(owner,old.id());
        if(c.sourceWeek()==null || c.weeks()<1 || c.weeks()>52)throw new IllegalArgumentException("Selecciona entre 1 y 52 semanas");
        var start=c.sourceWeek().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        var all=quests.findByOwnerId(owner);
        var source=all.stream().filter(q -> !q.isExcused() && q.getScheduledDate()!=null &&
            !q.getScheduledDate().isBefore(start) && q.getScheduledDate().isBefore(start.plusWeeks(1))).toList();
        if(source.isEmpty() || source.size()*c.weeks()>366)throw new IllegalArgumentException("Semana vacía o demasiadas sesiones (máximo 366)");
        for(var q:source)for(int n=1;n<=c.weeks();n++)date(q.getScheduledDate().plusWeeks(n));
        var plan=new TrainingPlan(UUID.randomUUID().toString(),owner,c.requestKey(),hash,start.plusWeeks(1),start.plusWeeks(c.weeks()).plusDays(6),1,"copy");
        plans.savePlan(plan);var result=new ArrayList<RoutineQuest>();var pauses=plans.pauses(owner);
        for(int n=1;n<=c.weeks();n++)for(var q:source) {
            var day=q.getScheduledDate().plusWeeks(n);
            // Do not duplicate a session already scheduled by another copy request.
            boolean duplicate=java.util.stream.Stream.concat(all.stream(),result.stream()).anyMatch(x -> !x.isExcused() && day.equals(x.getScheduledDate()) &&
                x.getTitle().equals(q.getTitle()) && ExerciseTargets.from(x).equals(ExerciseTargets.from(q)));
            if(!duplicate)result.add(create(owner,plan.id(),q.getTitle(),ExerciseTargets.from(q),day,pauses));
        }
        quests.saveNewSessions(result);
        result.forEach(q -> events.session("scheduled",q,false));
        return result;
    }
    private List<RoutineQuest> change(String owner,ChangeSession c) {
        var all=quests.findByOwnerId(owner);
        var selected=all.stream().filter(q -> q.getQuestId().equals(c.questId())).findFirst().orElseThrow(() -> new NoSuchElementException("Sesión no encontrada"));
        if(selected.getScheduledDate()==null || selected.getScheduledDate().isBefore(today()) || selected.getStatus()==RoutineStatus.COMPLETED || selected.isExcused())
            throw new IllegalStateException("Solo se pueden cambiar sesiones pendientes de hoy o futuras");
        if(c.title()!=null)ExerciseTargets.title(c.title());
        long shift=c.date()==null?0:ChronoUnit.DAYS.between(selected.getScheduledDate(),c.date());
        var changed=all.stream().filter(q -> q==selected || c.futureSeries() && selected.getPlanId()!=null && selected.getPlanId().equals(q.getPlanId()) &&
            q.getScheduledDate()!=null && !q.getScheduledDate().isBefore(selected.getScheduledDate()) && !q.isExcused() && q.getStatus()!=RoutineStatus.COMPLETED).toList();
        for(var q:changed) {
            if(c.date()!=null)date(q.getScheduledDate().plusDays(shift));
            if(c.exercises()!=null && q.getExercises().stream().anyMatch(e -> e.getCompletedSets()>0 || e.getCompletedReps()>0 || e.getCompletedWeightKg()>0))
                throw new IllegalStateException("No se pueden reemplazar ejercicios con actividad registrada");
        }
        var resolved = c.exercises()==null || c.cancel() ? null : targets.resolve(owner, c.exercises());
        var pauses=plans.pauses(owner);
        for(var q:changed) {
            if(c.cancel())q.setStatus(RoutineStatus.CANCELLED);
            else {
                if(c.date()!=null){if(q.getOriginalScheduledDate()==null)q.setOriginalScheduledDate(q.getScheduledDate());q.setScheduledDate(q.getScheduledDate().plusDays(shift));}
                if(c.title()!=null || resolved!=null)q.editTargets(c.title()==null?q.getTitle():c.title().trim(),resolved==null?q.getExercises():exercises(resolved));
                if(pauses.stream().anyMatch(p -> p.covers(q.getScheduledDate())))q.setStatus(RoutineStatus.PAUSED);
            }
            quests.save(q);
            events.session(c.cancel()?"cancelled":"rescheduled",q,false);
        }
        return changed;
    }
    private TrainingPause pause(String owner,Pause p) {
        if(p.end()!=null)date(p.end());
        if(p.reason()==null || !Set.of("PERSONAL","HEALTH","AGENDA").contains(p.reason()))throw new IllegalArgumentException("Motivo inválido");
        if(plans.pauses(owner).stream().anyMatch(x -> x.end()==null || !x.end().isBefore(today())))throw new IllegalStateException("Ya tienes una pausa activa");
        var pause=new TrainingPause(UUID.randomUUID().toString(),owner,today(),p.end(),p.reason());
        plans.savePause(pause);
        events.pause(pause,today(),false,quests.updatePause(owner,today(),p.end(),false));
        return pause;
    }
    private Map<String,String> resume(String owner) {
        var active=plans.pauses(owner).stream()
            .filter(p -> p.end()==null || !p.end().isBefore(today())).findFirst()
            .orElseThrow(() -> new IllegalStateException("No tienes una pausa activa"));
        plans.savePause(new TrainingPause(active.id(),owner,active.start(),today().minusDays(1),active.reason()));
        events.pause(active,today(),true,quests.updatePause(owner,today(),active.end(),true));
        return Map.of("message","Planificación reanudada. Revisa tus sesiones desde hoy.");
    }
}
