package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.ports.inbound.RecordExerciseUseCase;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
@RestController
@RequestMapping("/api/quests")
public class ExerciseExecutionController {
    private final RecordExerciseUseCase useCase;
    private final QuestAccess access;
    public ExerciseExecutionController(RecordExerciseUseCase useCase,QuestAccess access) { this.useCase=useCase;this.access=access; }
    public record Execution(int sets,int reps,double weightKg) {}
    @PutMapping("/{questId}/exercises/{exerciseId}")
    public ResponseEntity<?> record(@PathVariable String questId,@PathVariable String exerciseId,@RequestBody Execution body,@RequestAttribute("userId") String userId) {
        access.requireOwner(userId,questId);
        try { useCase.execute(questId,exerciseId,body.sets(),body.reps(),body.weightKg()); return ResponseEntity.noContent().build(); }
        catch (IllegalArgumentException e) { return ResponseEntity.badRequest().body(java.util.Map.of("message",e.getMessage())); }
        catch (IllegalStateException e) { return ResponseEntity.status(409).body(java.util.Map.of("message",e.getMessage())); }
    }
}
