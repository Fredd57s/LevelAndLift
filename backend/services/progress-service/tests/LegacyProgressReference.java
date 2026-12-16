import com.level_and_lift.project.core.progression.*;
import com.level_and_lift.project.core.routine_planner.*;
import java.time.*;
import java.util.*;
public class LegacyProgressReference {
    static final Clock clock=Clock.fixed(Instant.parse("2026-11-03T16:00:00Z"),ZoneId.of("America/Guayaquil"));
    static RoutineQuest q(String id,LocalDate day,String status){
        var e=new Exercise(id+"e","Squat",3,10,20);e.registerExecution(3,10,20);
        var q=new RoutineQuest(id,"Rutina",List.of(e),1000);q.setScheduledDate(day);q.setStatus(RoutineStatus.valueOf(status));
        if(status.equals("COMPLETED"))q.setCompletedAt(day.atTime(12,0).atZone(clock.getZone()).toInstant());return q;
    }
    static String json(ComplianceStreak.Summary s){return String.format(Locale.ROOT,"{\"currentDays\":%d,\"bestDays\":%d,\"currentWeeks\":%d,\"bestWeeks\":%d,\"completedDaysThisWeek\":%d,\"plannedDaysThisWeek\":%d,\"pausedSessionsThisWeek\":%d,\"rescheduledSessionsThisWeek\":%d}",s.currentDays(),s.bestDays(),s.currentWeeks(),s.bestWeeks(),s.completedDaysThisWeek(),s.plannedDaysThisWeek(),s.pausedSessionsThisWeek(),s.rescheduledSessionsThisWeek());}
    public static void main(String[] args){
        var today=LocalDate.now(clock);var history=new ArrayList<RoutineQuest>();
        history.add(q("a",today.minusWeeks(2),"COMPLETED"));history.add(q("b",today.minusWeeks(1),"COMPLETED"));history.add(q("p",today.minusDays(6),"PAUSED"));history.add(q("c",today,"COMPLETED"));history.add(q("d",today,"PENDING"));
        var rule=new ComplianceStreak();String first=json(rule.calculate(history,clock));history.set(4,q("d",today,"COMPLETED"));String second=json(rule.calculate(history,clock));var late=q("late",today.minusDays(1),"COMPLETED");late.setCompletedAt(clock.instant());history.add(late);String third=json(rule.calculate(history,clock));
        var weeks=new ArrayList<RoutineQuest>();for(int i=1;i<=3;i++)weeks.add(q("w"+i,LocalDate.of(2026,10,26).minusWeeks(i),"COMPLETED"));
        var stagnated=new WeeklyStagnation().detect(weeks,Clock.fixed(Instant.parse("2026-11-01T15:00:00Z"),clock.getZone()));
        System.out.println("{\"initial\":"+first+",\"completed\":"+second+",\"late\":"+third+",\"stagnated\":[\""+String.join("\",\"",stagnated)+"\"]}");
    }
}
