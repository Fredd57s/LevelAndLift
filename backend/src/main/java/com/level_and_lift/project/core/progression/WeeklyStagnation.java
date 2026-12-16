package com.level_and_lift.project.core.progression;
import com.level_and_lift.project.core.routine_planner.*;
import java.time.*;
import java.time.temporal.TemporalAdjusters;
import java.util.*;
public class WeeklyStagnation {
    public List<String> detect(List<RoutineQuest> history,Clock clock){
        var currentWeek=LocalDate.now(clock).with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        Map<String,Map<LocalDate,Double>> volumes=new HashMap<>();
        for(var q:history){
            if(q.getStatus()!=RoutineStatus.COMPLETED || q.getCompletedAt()==null)continue;
            var week=q.getCompletedAt().atZone(clock.getZone()).toLocalDate().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
            if(!week.isBefore(currentWeek) || week.isBefore(currentWeek.minusWeeks(3)))continue;
            for(var e:q.getExercises())if(e.isCompleted())volumes.computeIfAbsent(e.getName().trim().toLowerCase(Locale.ROOT), k -> new HashMap<>()).merge(week,e.getCompletedWeightKg()*e.getCompletedSets()*e.getCompletedReps(),Double::sum);
        }
        var detector=new StagnationDetector();
        return volumes.entrySet().stream().filter(entry -> {
            var weeks=entry.getValue();
            double a=weeks.getOrDefault(currentWeek.minusWeeks(3),0.0),b=weeks.getOrDefault(currentWeek.minusWeeks(2),0.0),c=weeks.getOrDefault(currentWeek.minusWeeks(1),0.0);
            return a>0 && b>0 && c>0 && detector.isStagnated(a,b,c);
        }).map(Map.Entry::getKey).sorted().toList();
    }
}
