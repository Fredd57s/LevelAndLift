package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.ports.inbound.CreateQuestUseCase;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import java.util.*;
@RestController
@RequestMapping("/api/quests")
public class CreateQuestController {
    private final CreateQuestUseCase create;
    public CreateQuestController(CreateQuestUseCase create){this.create=create;}
    public record Request(String title,List<CreateQuestUseCase.Target> exercises,java.time.LocalDate scheduledDate) {}
    @PostMapping public ResponseEntity<?> create(@RequestAttribute("userId") String userId,@RequestBody Request body){
        try { return ResponseEntity.status(201).body(create.execute(userId,body.title(),body.exercises(),body.scheduledDate())); }
        catch(IllegalArgumentException e){return ResponseEntity.badRequest().body(Map.of("message",e.getMessage()));}
    }
}
