package com.level_and_lift.project.adapters.api;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import com.level_and_lift.project.adapters.notifications.*;
import java.util.List;
@RestController @RequestMapping("/api/notifications")
public class InboxController {
    private final InboxRepository messages;
    public InboxController(InboxRepository messages){this.messages=messages;}
    @GetMapping public List<InboxMessage> list(@RequestAttribute("userId")String owner){return messages.findTop100ByOwnerIdOrderByCreatedAtDesc(owner);}
    @PutMapping("/{id}/read") public ResponseEntity<?> read(@PathVariable String id,@RequestAttribute("userId")String owner){
        var found=messages.findById(id);if(found.isEmpty() || !owner.equals(found.get().ownerId))return ResponseEntity.notFound().build();
        var m=found.get();m.read=true;messages.save(m);return ResponseEntity.noContent().build();
    }
}
