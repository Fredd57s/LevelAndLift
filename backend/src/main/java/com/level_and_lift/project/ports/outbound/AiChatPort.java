package com.level_and_lift.project.ports.outbound;

import com.level_and_lift.project.core.ai.ChatMessage;

import java.util.List;

public interface AiChatPort {

    String reply(List<ChatMessage> messages);

    default String replyWithContext(List<ChatMessage> messages, java.util.Map<String,Object> context) { return reply(messages); }
}