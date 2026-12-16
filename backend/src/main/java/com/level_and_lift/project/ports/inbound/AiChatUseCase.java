package com.level_and_lift.project.ports.inbound;

import com.level_and_lift.project.core.ai.ChatMessage;

import java.util.List;

public interface AiChatUseCase {

    String chat(String userId, List<ChatMessage> messages);

    class Unavailable extends RuntimeException {
        public Unavailable(String message) {
            super(message);
        }
    }

    class Busy extends RuntimeException {
        public Busy(String message) {
            super(message);
        }
    }
}