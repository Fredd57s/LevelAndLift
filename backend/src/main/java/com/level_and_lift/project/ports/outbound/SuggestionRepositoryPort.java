package com.level_and_lift.project.ports.outbound;
import com.level_and_lift.project.core.progression.TrainingSuggestion;
import java.util.List;
public interface SuggestionRepositoryPort {
    List<TrainingSuggestion> recent(String owner);
    void save(TrainingSuggestion suggestion);
}
