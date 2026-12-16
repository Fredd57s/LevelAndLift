package com.level_and_lift.project.ports.inbound;
import java.util.Map;
import com.level_and_lift.project.core.progression.TrainingSuggestion;
public interface ProgressionUseCase {
    Map<String,Object> overview(String owner);
    TrainingSuggestion recommend(String owner,String questId,String exercise);
}
