package com.level_and_lift.project.adapters.api;

import com.level_and_lift.project.core.ai.ChatMessage;
import com.level_and_lift.project.ports.inbound.AiChatUseCase;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/ai/chat")
public class AiChatController {

    private final AiChatUseCase chat;

    public AiChatController(AiChatUseCase chat) {
        this.chat = chat;
    }

    public record ChatRequest(List<ChatMessage> messages) {
    }

    public record ChatResponse(String answer) {
    }

    @PostMapping
    public ChatResponse send(
            @RequestAttribute("userId") String userId,
            @RequestBody ChatRequest request
    ) {
        return new ChatResponse(
                chat.chat(userId, request.messages())
        );
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<Map<String, String>> invalid(
            IllegalArgumentException exception
    ) {
        return ResponseEntity.badRequest().body(
                Map.of("message", exception.getMessage())
        );
    }

    @ExceptionHandler(AiChatUseCase.Busy.class)
    public ResponseEntity<Map<String, String>> busy(
            AiChatUseCase.Busy exception
    ) {
        return ResponseEntity.status(429).body(
                Map.of("message", exception.getMessage())
        );
    }

    @ExceptionHandler(AiChatUseCase.Unavailable.class)
    public ResponseEntity<Map<String, String>> unavailable(
            AiChatUseCase.Unavailable exception
    ) {
        return ResponseEntity.status(503).body(
                Map.of("message", exception.getMessage())
        );
    }
}