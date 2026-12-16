package com.level_and_lift.project.core.application;

import com.level_and_lift.project.core.ai.ChatMessage;
import com.level_and_lift.project.ports.inbound.AiChatUseCase;
import com.level_and_lift.project.ports.outbound.AiChatPort;

import java.util.ArrayList;
import java.util.List;

public final class AiChatService implements AiChatUseCase {

    private final AiChatPort ai;

    public AiChatService(AiChatPort ai) {
        this.ai = ai;
    }

    @Override
    public String chat(String userId, List<ChatMessage> messages) {
        if (userId == null || userId.isBlank()) {
            throw new IllegalArgumentException(
                    "Debes iniciar sesión para utilizar el chat."
            );
        }

        if (messages == null || messages.isEmpty()) {
            throw new IllegalArgumentException(
                    "Escribe una pregunta."
            );
        }

        if (messages.size() > 11 || messages.size() % 2 == 0) {
            throw new IllegalArgumentException(
                    "La conversación enviada no es válida. Inicia una nueva."
            );
        }

        List<ChatMessage> clean = new ArrayList<>();
        int totalCharacters = 0;

        for (int i = 0; i < messages.size(); i++) {
            ChatMessage message = messages.get(i);

            if (message == null
                    || message.role() == null
                    || message.content() == null) {
                throw new IllegalArgumentException(
                        "La conversación contiene un mensaje inválido."
                );
            }

            String expectedRole = i % 2 == 0 ? "user" : "assistant";

            if (!expectedRole.equals(message.role())) {
                throw new IllegalArgumentException(
                        "El orden de los mensajes no es válido."
                );
            }

            String content = message.content().trim();
            int limit = "user".equals(expectedRole) ? 1500 : 4000;

            if (content.isEmpty() || content.length() > limit) {
                throw new IllegalArgumentException(
                        "El mensaje está vacío o supera el tamaño permitido."
                );
            }

            totalCharacters += content.length();
            clean.add(new ChatMessage(expectedRole, content));
        }

        if (totalCharacters > 10000) {
            throw new IllegalArgumentException(
                    "La conversación es demasiado larga. Inicia una nueva."
            );
        }

        return ai.reply(List.copyOf(clean));
    }
}