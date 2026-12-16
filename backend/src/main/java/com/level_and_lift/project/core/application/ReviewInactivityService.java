package com.level_and_lift.project.core.application;
import java.time.*;
import java.util.*;
import java.util.stream.Collectors;
import com.level_and_lift.project.core.routine_planner.*;
import com.level_and_lift.project.core.rpg_engine.PlayerStats;
import com.level_and_lift.project.ports.outbound.*;
public class ReviewInactivityService {
    private final RoutineQuestRepositoryPort quests;
    private final Clock clock;
    public ReviewInactivityService(RoutineQuestRepositoryPort quests,Clock clock){this.quests=quests;this.clock=clock;}
    public void review(String owner,PlayerStats player){
        var today=LocalDate.now(clock);
        var history=quests.findByOwnerId(owner);
        var days=history.stream().filter(q -> !q.isExcused() && q.getScheduledDate()!=null && q.getScheduledDate().isBefore(today)).collect(Collectors.groupingBy(RoutineQuest::getScheduledDate));
        for(var day:days.values()){
            if(day.stream().allMatch(RoutineQuest::isInactivityReviewed))continue;
            if(day.stream().anyMatch(q -> q.getStatus()!=RoutineStatus.COMPLETED || q.getCompletedAt()==null || q.getCompletedAt().atZone(clock.getZone()).toLocalDate().isAfter(q.getScheduledDate())))player.applyInactivityPenalty();
            for(var q:day){q.setInactivityReviewed(true);quests.save(q);}
        }
        player.applyCompliance(new com.level_and_lift.project.core.progression.ComplianceStreak().calculate(history,clock));
    }
}
