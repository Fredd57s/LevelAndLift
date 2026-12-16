package com.level_and_lift.project.adapters.api;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import com.level_and_lift.project.ports.inbound.ProgressionUseCase;
import java.util.*;
@RestController @RequestMapping("/api/progression")
public class ProgressionController {
    private final ProgressionUseCase progression;
    public ProgressionController(ProgressionUseCase progression){this.progression=progression;}
    @GetMapping public Map<String,Object> get(@RequestAttribute("userId")String owner){return progression.overview(owner);}
    public record Request(String questId,String exercise){}
    @PostMapping("/recommendation") public ResponseEntity<?> recommend(@RequestAttribute("userId")String owner,@RequestBody Request body){
        return ResponseEntity.ok(progression.recommend(owner,body.questId(),body.exercise()));
    }
}
