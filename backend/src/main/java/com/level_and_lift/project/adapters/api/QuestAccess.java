package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.ports.outbound.RoutineQuestRepositoryPort;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;
@Component
public class QuestAccess {
    private final RoutineQuestRepositoryPort quests;
    public QuestAccess(RoutineQuestRepositoryPort quests){this.quests=quests;}
    public void requireOwner(String userId,String questId){
        var quest=quests.findById(questId).orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND));
        if(!userId.equals(quest.getOwnerId()))throw new ResponseStatusException(HttpStatus.NOT_FOUND);
    }
}
