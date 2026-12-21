package com.level_and_lift.project;

import com.level_and_lift.project.adapters.ai.OllamaChatAdapter;
import com.level_and_lift.project.core.application.AiChatService;
import com.level_and_lift.project.core.ai.ChatMessage;
import com.level_and_lift.athleteprofile.adapters.JdbcProfileStore;
import com.level_and_lift.athleteprofile.application.ProfileService;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.*;
import org.flywaydb.core.Flyway;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.*;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.reactive.function.client.WebClient;
import tools.jackson.databind.ObjectMapper;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.atomic.AtomicReference;
import static org.junit.jupiter.api.Assertions.*;

class ProfileAiConsentTest {
    @Test void actualModelRequestContainsOnlyAuthorizedFieldsAndChangesOnEveryRequest() throws Exception {
        var source = new SingleConnectionDataSource("jdbc:h2:mem:profile_ai;MODE=PostgreSQL;DB_CLOSE_DELAY=-1", "sa", "", true);
        Flyway.configure().dataSource(source).locations("classpath:db/profile").table("profile_schema_history").load().migrate();
        var profiles = new ProfileService(new JdbcProfileStore(new JdbcTemplate(source), new TransactionTemplate(new DataSourceTransactionManager(source))));
        AtomicReference<String> captured = new AtomicReference<>();
        var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/api/chat", request -> {
            try (request) {
                captured.set(new String(request.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
                byte[] answer = "{\"done\":true,\"message\":{\"content\":\"Respuesta de prueba\"}}".getBytes(StandardCharsets.UTF_8);
                request.getResponseHeaders().set("Content-Type", "application/json");
                request.sendResponseHeaders(200, answer.length); request.getResponseBody().write(answer);
            }
        });
        server.start();
        try {
            var adapter = new OllamaChatAdapter(WebClient.builder(), true, "http://127.0.0.1:" + server.getAddress().getPort(), "test-model");
            var chat = new AiChatService(adapter, profiles::authorizedContext);
            var messages = List.of(new ChatMessage("user", "Ayúdame a entrenar"));
            var draft = new HashMap<String,Object>(Map.of("version", 0, "goal", "STRENGTH", "experience", "BEGINNER", "equipment", List.of("DUMBBELLS")));
            profiles.update("account-a", draft);
            assertEquals("Respuesta de prueba", chat.chat("account-a", messages));
            assertFalse(captured.get().contains("STRENGTH")); assertFalse(captured.get().contains("BEGINNER"));
            draft.put("version", 1); draft.put("sharedFields", List.of("goal")); profiles.update("account-a", draft);
            chat.chat("account-a", messages);
            assertTrue(captured.get().contains("STRENGTH"));
            assertFalse(captured.get().contains("BEGINNER")); assertFalse(captured.get().contains("DUMBBELLS")); assertFalse(captured.get().contains("account-a"));
            chat.chat("account-b", messages); assertFalse(captured.get().contains("STRENGTH"));
            draft.put("version", 2); draft.put("sharedFields", List.of()); profiles.update("account-a", draft);
            chat.chat("account-a", messages); assertFalse(captured.get().contains("STRENGTH"));
        } finally { server.stop(0); source.destroy(); }
    }
}
