package com.level_and_lift.project.ports.inbound;
import java.util.List;
import com.level_and_lift.project.core.routine_planner.RoutineQuest;
public interface ListQuestsUseCase { List<RoutineQuest> execute(String ownerId); }
