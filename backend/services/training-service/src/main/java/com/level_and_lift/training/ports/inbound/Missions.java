package com.level_and_lift.training.ports.inbound;

import com.level_and_lift.training.core.routine_planner.RoutineQuest;
import java.util.List;

public interface Missions extends CreateQuestUseCase {
    List<RoutineQuest> list(String owner);
    void record(String owner,String id,String exercise,int sets,int reps,double weight);
    void complete(String owner,String id,String token);
}
