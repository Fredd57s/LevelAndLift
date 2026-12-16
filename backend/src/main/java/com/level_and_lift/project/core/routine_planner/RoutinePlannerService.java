package com.level_and_lift.project.core.routine_planner;

public class RoutinePlannerService {

    private static final double MINIMUM_COMPLETION_THRESHOLD = 0.80; // 80%

    public RoutineStatus evaluateQuestCompletion(RoutineQuest quest) {
        double rate = quest.calculateCompletionRate();

        if (rate >= MINIMUM_COMPLETION_THRESHOLD) {
            quest.setStatus(RoutineStatus.COMPLETED);
        } else if (rate > 0.0) {
            quest.setStatus(RoutineStatus.PARTIAL);
        } else {
            quest.setStatus(RoutineStatus.FAILED);
        }

        return quest.getStatus();
    }
}