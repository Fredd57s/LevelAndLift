package com.level_and_lift.project.adapters.api;

import com.level_and_lift.project.ports.inbound.CompleteRoutineUseCase;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/quests")

public class QuestController {

    private final CompleteRoutineUseCase completeRoutineUseCase;
    private final QuestAccess access;

    public QuestController(CompleteRoutineUseCase completeRoutineUseCase, QuestAccess access) {
        this.completeRoutineUseCase = completeRoutineUseCase;
        this.access=access;
    }

    @PostMapping("/complete")
    public ResponseEntity<String> completeQuest(@RequestBody CompleteQuestRequest request, @RequestAttribute("userId") String userId) {
        access.requireOwner(userId,request.questId());
        try {
            completeRoutineUseCase.execute(
                    userId,
                    request.questId(),
                    false
            );

            return ResponseEntity.ok("¡Misión completada con éxito! XP y HP actualizados.");

        } catch (IllegalStateException e) {
            return ResponseEntity.badRequest().body(e.getMessage());
        } catch (Exception e) {
            return ResponseEntity.internalServerError().body("Error al procesar la misión.");
        }
    }
}