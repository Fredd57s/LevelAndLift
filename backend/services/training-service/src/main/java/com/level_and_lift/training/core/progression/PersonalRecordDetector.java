package com.level_and_lift.training.core.progression;
import com.level_and_lift.training.core.routine_planner.*;
import java.util.*;
public class PersonalRecordDetector {
    private String key(Exercise e){return e.getName().trim().toLowerCase(Locale.ROOT);}
    private double volume(Exercise e){return e.getCompletedWeightKg()*e.getCompletedSets()*e.getCompletedReps();}
    public boolean isRecord(RoutineQuest current,List<RoutineQuest> history){
        Map<String,Double> previous=new HashMap<>();
        for(var q:history) for(var e:q.getExercises())previous.merge(key(e),volume(e),Math::max);
        return current.getExercises().stream().filter(Exercise::isCompleted).anyMatch(e -> previous.getOrDefault(key(e),0.0)>0 && volume(e)>previous.get(key(e)));
    }
}
