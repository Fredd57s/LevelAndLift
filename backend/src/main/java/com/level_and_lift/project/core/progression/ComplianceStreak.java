package com.level_and_lift.project.core.progression;

import com.level_and_lift.project.core.routine_planner.*;
import java.time.*;
import java.time.temporal.TemporalAdjusters;
import java.util.*;
import java.util.stream.Collectors;

/** Rebuildable from session history: rest, cancelled and paused sessions are neutral. */
public class ComplianceStreak {
    public record Summary(int currentDays,int bestDays,int currentWeeks,int bestWeeks,
                          int completedDaysThisWeek,int plannedDaysThisWeek,int pausedSessionsThisWeek,
                          int rescheduledSessionsThisWeek) {}
    private boolean onTime(RoutineQuest q,Clock clock) {
        return q.getStatus()==RoutineStatus.COMPLETED && q.getCompletedAt()!=null &&
            !q.getCompletedAt().atZone(clock.getZone()).toLocalDate().isAfter(q.getScheduledDate());
    }
    public Summary calculate(List<RoutineQuest> sessions,Clock clock) {
        var today=LocalDate.now(clock);
        var week=today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        var days=sessions.stream().filter(q -> q.getScheduledDate()!=null && !q.isExcused())
            .collect(Collectors.groupingBy(RoutineQuest::getScheduledDate,TreeMap::new,Collectors.toList()));
        int current=0,best=0;
        for(var entry:days.entrySet()) {
            if(entry.getKey().isAfter(today))break;
            if(entry.getValue().stream().allMatch(q -> onTime(q,clock))) {current++;best=Math.max(best,current);}
            else if(entry.getKey().isBefore(today))current=0;
        }
        var weeks=new TreeMap<LocalDate,List<RoutineQuest>>();
        days.forEach((date,qs) -> weeks.computeIfAbsent(date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)),x -> new ArrayList<>()).addAll(qs));
        int cw=0,bw=0;
        for(var entry:weeks.entrySet()) {
            if(entry.getKey().isAfter(week))break;
            if(entry.getValue().stream().allMatch(q -> !q.getScheduledDate().isAfter(today) && onTime(q,clock))) {cw++;bw=Math.max(bw,cw);}
            else if(entry.getKey().isBefore(week))cw=0;
        }
        var thisWeek=days.entrySet().stream().filter(e -> !e.getKey().isBefore(week) && e.getKey().isBefore(week.plusWeeks(1))).toList();
        int done=(int)thisWeek.stream().filter(e -> !e.getKey().isAfter(today) && e.getValue().stream().allMatch(q -> onTime(q,clock))).count();
        int paused=(int)sessions.stream().filter(q -> inWeek(q,week) && q.getStatus()==RoutineStatus.PAUSED).count();
        int moved=(int)sessions.stream().filter(q -> inWeek(q,week) && q.getOriginalScheduledDate()!=null && !q.getScheduledDate().equals(q.getOriginalScheduledDate())).count();
        return new Summary(current,best,cw,bw,done,thisWeek.size(),paused,moved);
    }
    private boolean inWeek(RoutineQuest q,LocalDate start){return q.getScheduledDate()!=null && !q.getScheduledDate().isBefore(start) && q.getScheduledDate().isBefore(start.plusWeeks(1));}
}
