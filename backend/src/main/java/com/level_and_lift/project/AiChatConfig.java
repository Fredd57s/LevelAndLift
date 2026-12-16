package com.level_and_lift.project;

import com.level_and_lift.project.core.application.AiChatService;
import com.level_and_lift.project.ports.inbound.AiChatUseCase;
import com.level_and_lift.project.ports.outbound.AiChatPort;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class AiChatConfig {

    @Bean
    public AiChatUseCase aiChatUseCase(AiChatPort aiChatPort) {
        return new AiChatService(aiChatPort);
    }
}