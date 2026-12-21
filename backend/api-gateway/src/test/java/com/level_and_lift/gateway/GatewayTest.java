package com.level_and_lift.gateway;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.springframework.boot.SpringApplication;
import org.springframework.context.ConfigurableApplicationContext;
import static org.junit.jupiter.api.Assertions.*;

@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class GatewayTest {
    private final HttpClient client = HttpClient.newHttpClient();
    private final List<HttpServer> servers = new ArrayList<>();
    private final AtomicInteger forwarded = new AtomicInteger();
    private final List<String> options = new ArrayList<>();
    private ConfigurableApplicationContext services;
    private ConfigurableApplicationContext legacy;
    private String base;

    @BeforeAll
    void start() throws IOException {
        options.add("--server.port=0");
        options.add("--gateway.validation-timeout=1s");
        for (String name : List.of("legacy","auth","training","progress","gamification","notification","ai")) {
            var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.setExecutor(Executors.newVirtualThreadPerTaskExecutor());
            server.createContext("/", request -> respond(name, request));
            server.start();
            servers.add(server);
            options.add("--gateway." + name + "=http://127.0.0.1:" + server.getAddress().getPort());
        }
        services = gateway("services");
        base = url(services);
        legacy = gateway("legacy");
    }

    private ConfigurableApplicationContext gateway(String mode) {
        var args = new ArrayList<>(options);
        args.add("--gateway.mode=" + mode);
        return SpringApplication.run(GatewayApplication.class, args.toArray(String[]::new));
    }

    private String url(ConfigurableApplicationContext app) {
        return "http://127.0.0.1:" + app.getEnvironment().getRequiredProperty("local.server.port");
    }

    @AfterAll
    void stop() {
        if (legacy != null) legacy.close();
        if (services != null) services.close();
        servers.forEach(server -> server.stop(0));
    }

    private void respond(String name, HttpExchange request) throws IOException {
        try (request) {
            String token = request.getRequestHeaders().getFirst("Authorization");
            int status = 200;
            String body;
            if (name.equals("auth") && request.getRequestURI().getPath().equals("/internal/auth/validate")) {
                request.getResponseHeaders().set("Content-Type", "application/json");
                body = "{\"userId\":\"550e8400-e29b-41d4-a716-446655440000\",\"username\":\"demo\"}";
                if ("Bearer revoked".equals(token)) status = 401;
                if ("Bearer invalid".equals(token)) body = "{}";
                if ("Bearer down".equals(token)) status = 500;
                if ("Bearer slow".equals(token)) {
                    try { Thread.sleep(1800); }
                    catch (InterruptedException e) { Thread.currentThread().interrupt(); }
                }
            } else {
                forwarded.incrementAndGet();
                if (request.getRequestHeaders().containsKey("X-User-Id")) status = 400;
                body = name + " " + request.getRequestMethod() + " " + request.getRequestURI()
                    + " " + token + " " + new String(request.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            }
            byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
            request.sendResponseHeaders(status, bytes.length);
            request.getResponseBody().write(bytes);
        }
    }

    private HttpResponse<String> call(String origin, String method, String path, String token) throws Exception {
        var request = HttpRequest.newBuilder(URI.create(origin + path)).timeout(Duration.ofSeconds(8))
            .header("X-User-Id", "untrusted").header("Content-Type", "application/json")
            .method(method, method.equals("GET") ? HttpRequest.BodyPublishers.noBody()
                : HttpRequest.BodyPublishers.ofString("{\"title\":\"Día\"}"));
        if (token != null) request.header("Authorization", "Bearer " + token);
        return client.send(request.build(), HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void legacyDelegatesSessionAndPreservesRequest() throws Exception {
        var result = call(url(legacy), "POST", "/api/planning/schedule?x=1", "revoked");
        assertEquals("legacy POST /api/planning/schedule?x=1 Bearer revoked {\"title\":\"Día\"}", result.body());
    }

    @Test
    void routesAllPublicContracts() throws Exception {
        for (String route : List.of(
                "auth POST /api/auth/login", "auth POST /api/auth/register", "auth POST /api/auth/logout",
                "training GET /api/athlete/profile", "training PUT /api/athlete/profile", "training GET /api/exercises?q=biceps&type=STRENGTH", "training GET /api/quests", "training POST /api/quests", "training POST /api/quests/complete",
                "training PUT /api/quests/q/exercises/e", "training POST /api/planning/schedule",
                "training PUT /api/planning/session", "training POST /api/planning/copy-week",
                "training POST /api/planning/pause", "training POST /api/planning/resume",
                "training GET /api/routine-templates", "training POST /api/routine-templates",
                "training GET /api/routine-templates/t", "training PUT /api/routine-templates/t",
                "training POST /api/routine-templates/t/schedule",
                "gamification GET /api/player/achievements?userId=other", "gamification GET /api/player/rewards",
                "gamification GET /api/player/stats?userId=other", "gamification POST /api/player/recover",
                "progress GET /api/progression/analytics?start=2026-01-01&end=2026-01-31",
                "progress GET /api/progression", "ai POST /api/progression/recommendation",
                "ai POST /api/ai/chat", "ai POST /api/ai/routine-draft",
                "notification GET /api/notifications", "notification GET /api/notifications/unread-count", "notification GET /api/notifications/preferences",
                "notification PUT /api/notifications/preferences", "notification PUT /api/notifications/n/read")) {
            var parts = route.split(" ");
            boolean anonymous = route.endsWith("/login") || route.endsWith("/register");
            var result = call(base, parts[1], parts[2], anonymous ? null : "valid");
            assertEquals(200, result.statusCode(), route + result.body());
            assertTrue(result.body().startsWith(route + (anonymous ? " null " : " Bearer valid ")), result.body());
        }
    }

    @Test
    void blocksUnauthorizedAndUnavailableValidation() throws Exception {
        int before = forwarded.get();
        assertEquals(401, call(base, "POST", "/api/auth/logout", null).statusCode());
        assertEquals(401, call(base, "GET", "/api/quests", "revoked").statusCode());
        assertEquals(401, call(base, "GET", "/api/exercises", null).statusCode());
        assertEquals(503, call(base, "GET", "/api/quests", "invalid").statusCode());
        assertEquals(503, call(base, "GET", "/api/quests", "down").statusCode());
        var slow = call(base, "GET", "/api/quests", "slow");
        assertEquals(504, slow.statusCode());
        assertTrue(slow.body().contains("\"message\""));
        assertEquals(before, forwarded.get());
    }

    @Test
    void limitsExposedEndpoints() throws Exception {
        assertEquals(200, call(base, "GET", "/health", null).statusCode());
        assertEquals(404, call(base, "GET", "/internal/auth/validate", "valid").statusCode());
        assertEquals(404, call(base, "GET", "/internal/ai/suggestions", "valid").statusCode());
        assertEquals(404, call(base, "GET", "/api/auth/login", null).statusCode());
        assertEquals(404, call(base, "POST", "/api/quests/unknown", "valid").statusCode());
    }

    @Test
    void routesConversationHistoryOnlyInServicesMode() throws Exception {
        String conversations = "/api/ai/conversations";
        assertEquals(401, call(base, "GET", conversations, null).statusCode());
        assertEquals(404, call(url(legacy), "GET", conversations, "valid").statusCode());
        assertTrue(call(base, "GET", conversations + "?limit=5", "valid").body()
            .startsWith("ai GET /api/ai/conversations?limit=5 Bearer valid"));
        assertTrue(call(base, "GET", conversations + "/demo", "valid").body()
            .startsWith("ai GET /api/ai/conversations/demo Bearer valid"));
        assertTrue(call(base, "DELETE", conversations + "/demo", "valid").body()
            .startsWith("ai DELETE /api/ai/conversations/demo Bearer valid"));
    }
}
