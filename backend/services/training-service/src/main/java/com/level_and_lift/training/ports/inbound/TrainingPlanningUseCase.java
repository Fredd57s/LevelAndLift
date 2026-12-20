package com.level_and_lift.training.ports.inbound;

import java.time.LocalDate;
import java.util.List;

public interface TrainingPlanningUseCase {
    sealed interface Command permits Schedule, ScheduleTemplate, CopyWeek, ChangeSession, Pause, Resume {}
    record Schedule(String requestKey, String title, List<CreateQuestUseCase.Target> exercises,
                    List<LocalDate> dates, LocalDate start, LocalDate end,
                    List<Integer> weekdays, Integer intervalWeeks) implements Command {
        public Schedule { if(intervalWeeks==null)intervalWeeks=1; }
    }
    record CopyWeek(String requestKey, LocalDate sourceWeek, int weeks) implements Command {}
    record Calendar(List<LocalDate> dates, LocalDate start, LocalDate end, List<Integer> weekdays, Integer intervalWeeks) {}
    record ScheduleTemplate(String templateId, Long version, String requestKey, Calendar calendar) implements Command {}
    record ChangeSession(String questId, LocalDate date, String title,
                         List<CreateQuestUseCase.Target> exercises, Boolean futureSeries,
                         Boolean cancel) implements Command {
        public ChangeSession { if(futureSeries==null)futureSeries=false;if(cancel==null)cancel=false; }
    }
    record Pause(LocalDate end, String reason) implements Command {}
    record Resume() implements Command {}
    Object execute(String owner, Command command);
}
