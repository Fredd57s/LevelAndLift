package com.level_and_lift.training.adapters.api;

import com.level_and_lift.training.ports.inbound.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.HttpStatus;
import java.util.*;
import java.time.LocalDate;

@RestController
@RequestMapping("/api/quests")
public record MissionController(Missions missions) {
    record Create(String title,List<CreateQuestUseCase.Target> exercises,LocalDate scheduledDate) {}
    record Execution(int sets,int reps,double weightKg) {}
    record Close(String questId,String userId,Boolean isPersonalRecord) {}

    @GetMapping
    Object list(@RequestAttribute("userId") String owner) {return missions.list(owner);}

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    Object create(@RequestAttribute("userId") String owner,@RequestBody Create body) {
        return missions.execute(owner,body.title(),body.exercises(),body.scheduledDate());
    }

    @PutMapping("/{id}/exercises/{exercise}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void update(@RequestAttribute("userId") String owner,@PathVariable String id,
                @PathVariable String exercise,@RequestBody Execution body) {
        missions.record(owner,id,exercise,body.sets(),body.reps(),body.weightKg());
    }

    @PostMapping("/complete")
    Object complete(@RequestAttribute("userId") String owner,@RequestHeader("Authorization") String token,
                    @RequestBody Close body) {
        missions.complete(owner,body.questId(),token);
        return Map.of("message","Misión completada. Recompensa pendiente.");
    }
}
