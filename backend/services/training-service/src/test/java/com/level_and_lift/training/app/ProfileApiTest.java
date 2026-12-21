package com.level_and_lift.training.app;
import com.level_and_lift.training.TrainingApplication;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.*;
import org.springframework.boot.SpringApplication;
import org.springframework.context.ConfigurableApplicationContext;
import java.net.*;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import tools.jackson.databind.ObjectMapper;
import static org.junit.jupiter.api.Assertions.*;

@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class ProfileApiTest {
    static final String A = "550e8400-e29b-41d4-a716-446655440000";
    static final String B = "550e8400-e29b-41d4-a716-446655440001";
    final ObjectMapper json = new ObjectMapper();
    final HttpClient http = HttpClient.newHttpClient();
    HttpServer auth;
    ConfigurableApplicationContext app;
    String base;
    @BeforeAll void start() throws Exception {
        auth = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        auth.createContext("/internal/auth/validate", request -> {
            try (request) {
                String token = request.getRequestHeaders().getFirst("Authorization");
                boolean valid = ("Bearer " + "a".repeat(43)).equals(token) || ("Bearer " + "b".repeat(43)).equals(token);
                byte[] body = json.writeValueAsString(Map.of("userId", ("Bearer " + "b".repeat(43)).equals(token) ? B : A, "username", "profile-test")).getBytes(StandardCharsets.UTF_8);
                request.getResponseHeaders().set("Content-Type", "application/json");
                request.sendResponseHeaders(("Bearer " + "c".repeat(43)).equals(token) ? 503 : valid ? 200 : 401, body.length);
                request.getResponseBody().write(body);
            }
        });
        auth.start();
        // The optional PostgreSQL URL must point to a DISPOSABLE test database.
        String url = System.getenv().getOrDefault("PROFILE_TEST_DB_URL", "jdbc:h2:mem:profile18;MODE=PostgreSQL;DB_CLOSE_DELAY=-1");
        app = SpringApplication.run(TrainingApplication.class,
            "--server.port=0", "--spring.datasource.url=" + url,
            "--spring.datasource.username=" + System.getenv().getOrDefault("PROFILE_TEST_DB_USER", "sa"),
            "--spring.datasource.password=" + System.getenv().getOrDefault("PROFILE_TEST_DB_PASSWORD", ""),
            "--profile.migrate-on-start=true", "--training.profile-context-token=test-secret", "--spring.flyway.enabled=true",
            "--AUTH_URL=http://127.0.0.1:" + auth.getAddress().getPort());
        base = "http://127.0.0.1:" + app.getEnvironment().getProperty("local.server.port");
    }
    @AfterAll void stop() { if (app != null) app.close(); if (auth != null) auth.stop(0); }
    @BeforeEach void clear() { app.getBean(org.springframework.jdbc.core.JdbcTemplate.class).update("DELETE FROM athlete_sports_profiles"); }
    HttpResponse<String> call(String method, String path, String token, Object body, boolean internal) throws Exception {
        var builder = HttpRequest.newBuilder(URI.create(base + path)).header("Content-Type", "application/json").header("X-User-Id", B);
        if (token != null) builder.header(internal ? "X-Service-Token" : "Authorization", internal ? token : "Bearer " + token);
        return http.send(builder.method(method, body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body))).build(), HttpResponse.BodyHandlers.ofString());
    }
    Map<String,Object> draft() { return new HashMap<>(Map.of("version", 0, "goal", "STRENGTH", "experience", "BEGINNER", "availableDays", List.of(1,3), "minutesPerSession", 45, "equipment", List.of("DUMBBELLS"), "sharedFields", List.of())); }
    Map<?,?> parsed(HttpResponse<String> response) { return json.readValue(response.body(), Map.class); }
    @Test void healthChecksTheActualDataSource() throws Exception {
        var response = call("GET", "/health", null, null, false);
        assertEquals(200, response.statusCode());
        assertEquals("UP", parsed(response).get("status"));
    }
    @Test void defaultsAreOptionalPrivateAndNotStoredByReading() throws Exception {
        var result = call("GET", "/api/athlete/profile", "a".repeat(43), null, false);
        assertEquals(200, result.statusCode());
        assertEquals(A, parsed(result).get("ownerId"));
        assertEquals(0, parsed(result).get("version"));
        assertEquals(List.of(), parsed(result).get("sharedFields"));
        assertTrue(result.headers().firstValue("Cache-Control").orElse("").contains("no-store"));
        assertEquals(0, app.getBean(org.springframework.jdbc.core.JdbcTemplate.class).queryForObject("SELECT COUNT(*) FROM athlete_sports_profiles", Integer.class));
    }
    @Test void savesReadsAndIsolatesOwnersIgnoringSpoofedHeader() throws Exception {
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), draft(), false).statusCode());
        assertEquals("STRENGTH", parsed(call("GET", "/api/athlete/profile", "a".repeat(43), null, false)).get("goal"));
        assertNull(parsed(call("GET", "/api/athlete/profile", "b".repeat(43), null, false)).get("goal"));
        var b = draft(); b.put("goal", "MOBILITY");
        assertEquals(200, call("PUT", "/api/athlete/profile", "b".repeat(43), b, false).statusCode());
        assertEquals("STRENGTH", parsed(call("GET", "/api/athlete/profile", "a".repeat(43), null, false)).get("goal"));
    }
    @Test void staleWritesAreRejectedWithoutChangingConsent() throws Exception {
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), draft(), false).statusCode());
        var stale = draft(); stale.put("sharedFields", List.of("goal"));
        assertEquals(409, call("PUT", "/api/athlete/profile", "a".repeat(43), stale, false).statusCode());
        assertEquals(List.of(), parsed(call("GET", "/api/athlete/profile", "a".repeat(43), null, false)).get("sharedFields"));
    }
    @Test void blankProfileCanBeSavedAndUpdatedAfterRegistration() throws Exception {
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), Map.of("version", 0), false).statusCode());
        var body = draft(); body.put("version", 1);
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), body, false).statusCode());
    }
    @Test void revokedMalformedAndMissingSessionsCannotReadOrWrite() throws Exception {
        for (String token : Arrays.asList(null, "bad", "r".repeat(43))) {
            assertEquals(401, call("GET", "/api/athlete/profile", token, null, false).statusCode());
            assertEquals(401, call("PUT", "/api/athlete/profile", token, draft(), false).statusCode());
        }
    }
    @Test void unavailableSessionValidationFailsClosed() throws Exception {
        assertEquals(503, call("GET", "/api/athlete/profile", "c".repeat(43), null, false).statusCode());
        assertEquals(503, call("PUT", "/api/athlete/profile", "c".repeat(43), draft(), false).statusCode());
    }
    @Test void concurrentUpdatesApplyExactlyOneVersion() throws Exception {
        var first = java.util.concurrent.CompletableFuture.supplyAsync(() -> {
            try { return call("PUT", "/api/athlete/profile", "a".repeat(43), draft(), false).statusCode(); }
            catch (Exception ex) { throw new RuntimeException(ex); }
        });
        var second = java.util.concurrent.CompletableFuture.supplyAsync(() -> {
            try { return call("PUT", "/api/athlete/profile", "a".repeat(43), draft(), false).statusCode(); }
            catch (Exception ex) { throw new RuntimeException(ex); }
        });
        assertEquals(Set.of(200, 409), Set.of(first.get(), second.get()));
        assertEquals(1, parsed(call("GET", "/api/athlete/profile", "a".repeat(43), null, false)).get("version"));
    }
    @Test void validatesEnumsBoundsTypesDuplicatesAndOwnerInjection() throws Exception {
        for (var entry : Map.<String,Object>ofEntries(
            Map.entry("goal", "whatever"), Map.entry("experience", "expert"), Map.entry("minutesPerSession", 9),
            Map.entry("availableDays", List.of(1,1)), Map.entry("equipment", List.of("<script>")),
            Map.entry("sharedFields", List.of("ownerId")), Map.entry("version", "0"), Map.entry("ownerId", B)).entrySet()) {
            var body = draft(); body.put(entry.getKey(), entry.getValue());
            assertEquals(400, call("PUT", "/api/athlete/profile", "a".repeat(43), body, false).statusCode(), entry.toString());
        }
        assertEquals(400, call("PUT", "/api/athlete/profile", "a".repeat(43), Map.of("version", 0, "sharedFields", List.of("goal")), false).statusCode());
    }
    @Test void internalContextSharesOnlySelectedGroupsAndRevokesImmediately() throws Exception {
        var body = draft(); body.put("sharedFields", List.of("goal", "availability"));
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), body, false).statusCode());
        var result = call("GET", "/internal/training/profile-context/" + A, "test-secret", null, true);
        assertEquals(200, result.statusCode());
        assertEquals(Map.of("goal", "STRENGTH", "availableDays", List.of(1,3), "minutesPerSession", 45), parsed(result).get("context"));
        assertEquals(Map.of(), parsed(call("GET", "/internal/training/profile-context/" + B, "test-secret", null, true)).get("context"));
        body.put("version", 1); body.put("sharedFields", List.of());
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), body, false).statusCode());
        assertEquals(Map.of(), parsed(call("GET", "/internal/training/profile-context/" + A, "test-secret", null, true)).get("context"));
    }
    @Test void internalContextIsNotAccessibleWithUserSessionOrWrongServiceSecret() throws Exception {
        for (String secret : Arrays.asList(null, "wrong")) assertEquals(401, call("GET", "/internal/training/profile-context/" + A, secret, null, true).statusCode());
        assertEquals(401, call("GET", "/internal/training/profile-context/" + A, "a".repeat(43), null, false).statusCode());
    }
    @Test void dataSurvivesApplicationRestartAndMigrationIsRepeatable() throws Exception {
        assertEquals(200, call("PUT", "/api/athlete/profile", "a".repeat(43), draft(), false).statusCode());
        app.close(); auth.stop(0); start();
        assertEquals("STRENGTH", parsed(call("GET", "/api/athlete/profile", "a".repeat(43), null, false)).get("goal"));
    }
}
