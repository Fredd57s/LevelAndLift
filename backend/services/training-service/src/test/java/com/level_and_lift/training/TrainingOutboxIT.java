package com.level_and_lift.training;

import static org.junit.jupiter.api.Assertions.*;

import com.level_and_lift.training.adapters.persistence.TrainingOutboxDispatch;
import com.level_and_lift.training.adapters.persistence.TrainingOutboxDispatch.Outcome;
import com.level_and_lift.training.ports.inbound.CreateQuestUseCase.Target;
import com.level_and_lift.training.ports.inbound.Missions;
import com.level_and_lift.training.ports.inbound.TrainingPlanningUseCase;
import com.level_and_lift.training.ports.outbound.Rewards;
import com.level_and_lift.training.ports.outbound.TrainingEventPublisher;
import com.rabbitmq.client.ConnectionFactory;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE, properties = {
    "spring.flyway.enabled=true", "training.outbox.enabled=false"
})
class TrainingOutboxIT {
    @Autowired JdbcTemplate db;
    @Autowired TransactionTemplate tx;
    @Autowired TrainingOutboxDispatch dispatch;
    @Autowired Missions missions;
    @Autowired TrainingPlanningUseCase planning;
    @Autowired Clock clock;
    @Autowired ObjectMapper json;

    @DynamicPropertySource
    static void configure(DynamicPropertyRegistry properties) {
        properties.add("TRAINING_DB_URL", () -> env("TRAINING_IT_DB_URL"));
        properties.add("TRAINING_DB_USER", () -> env("TRAINING_IT_USER"));
        properties.add("TRAINING_DB_PASSWORD", () -> env("TRAINING_IT_PASSWORD"));
        properties.add("RABBITMQ_HOST", () -> "127.0.0.1");
        properties.add("RABBITMQ_PORT", () -> env("TRAINING_IT_RABBIT_PORT"));
        properties.add("RABBITMQ_USER", () -> env("TRAINING_IT_USER"));
        properties.add("RABBITMQ_PASSWORD", () -> env("TRAINING_IT_PASSWORD"));
        properties.add("RABBITMQ_VHOST", () -> "levelandlift");
    }

    @TestConfiguration(proxyBeanMethods = false)
    static class HealthAuthorization {
        @Bean @Primary
        Rewards reserveWithoutGameService() {
            return new Rewards() {
                @Override public void reserve(String owner, String questId) {}
                @Override public void release(String owner, String questId) {}
            };
        }
    }

    @Test
    void savesAndRecoversStableEventsWithPostgresAndRabbitMq() throws Exception {
        var manifest = json.readTree(Path.of("../../infrastructure/rabbitmq/topology.json").toFile());
        assertEquals(manifest.get("maxBodyBytes").asInt(), TrainingEventPublisher.MAX_BODY_BYTES);
        String exchange = manifest.get("exchange").asString();
        JsonNode consumers = manifest.get("consumers");
        var broker = new ConnectionFactory();
        broker.setHost("127.0.0.1");
        broker.setPort(Integer.parseInt(env("TRAINING_IT_RABBIT_PORT")));
        broker.setUsername(env("TRAINING_IT_USER"));
        broker.setPassword(env("TRAINING_IT_PASSWORD"));
        broker.setVirtualHost(manifest.get("vhost").asString());
        broker.setAutomaticRecoveryEnabled(false);

        String owner = UUID.randomUUID().toString();
        var today = LocalDate.now(clock);
        var exercise = new Target("Elevación lateral", 2, 10, 5);

        tx.executeWithoutResult(status -> {
            missions.execute(owner, "Evento que debe revertirse", List.of(exercise), today);
            status.setRollbackOnly();
        });
        assertEquals(0, count("select count(*) from routine_quests"));
        assertEquals(0, count("select count(*) from training_outbox"));

        rabbit("stop_app");
        var quest = missions.execute(owner, "Sesión de recuperación", List.of(exercise), today);
        assertEquals(1, count("select count(*) from routine_quests"));
        String id = db.queryForObject("select event_id from training_outbox", String.class);
        String original = db.queryForObject("select payload from training_outbox", String.class);
        var failedAt = clock.instant();
        assertEquals(Outcome.DEFERRED, dispatch.publishNext());
        assertEquals("BROKER_UNAVAILABLE", state(id));
        assertFalse(nextAttempt(id).isBefore(failedAt.plusSeconds(2).minusMillis(1)));
        assertEquals(1, count("select count(*) from training_outbox where published_at is null"));

        rabbit("start_app");
        try (var connection = broker.newConnection(); var channel = connection.createChannel()) {
            channel.exchangeDeclare(exchange, "topic", true);
        }
        waitUntilDue(id);
        assertEquals(Outcome.DEFERRED, dispatch.publishNext());
        assertEquals("UNROUTABLE", state(id));
        assertEquals(2, db.queryForObject("select attempts from training_outbox where event_id=?", Integer.class, id));
        assertEquals(1, count("select count(*) from training_outbox where published_at is null"));

        // Declare the public bindings used by the three consumers in the shared #17 contract.
        try (var connection = broker.newConnection(); var channel = connection.createChannel()) {
            for (var consumer : consumers) {
                var queue = consumer.get("queue").asString();
                channel.queueDeclare(queue, true, false, false, null);
                for (var type : consumer.get("bindings")) {
                    channel.queueBind(queue, exchange, type.asString());
                }
            }
        }

        waitUntilDue(id);
        assertEquals(Outcome.PUBLISHED, dispatch.publishNext());
        assertEquals(original, db.queryForObject("select payload from training_outbox where event_id=?", String.class, id));
        assertNull(state(id));
        String mission = quest.getQuestId();
        planning.execute(owner, new TrainingPlanningUseCase.ChangeSession(mission, null, "Sesión principal", null, false, false));
        planning.execute(owner, new TrainingPlanningUseCase.Pause(today, "AGENDA"));
        planning.execute(owner, new TrainingPlanningUseCase.Resume());
        missions.record(owner, mission, quest.getExercises().getFirst().getId(), 2, 10, 5);
        missions.complete(owner, mission);
        var cancelled = missions.execute(owner, "Sesión cancelada", List.of(exercise), today.plusDays(1));
        planning.execute(owner, new TrainingPlanningUseCase.ChangeSession(cancelled.getQuestId(), null, null, null, false, true));

        for (int n = 0; n < 6; n++) {
            assertEquals(Outcome.PUBLISHED, dispatch.publishNext());
        }
        assertEquals(Outcome.EMPTY, dispatch.publishNext());
        assertEquals(7, count("select count(*) from training_outbox where published_at is not null"));

        // The recipients can come back after the producer publishes.
        rabbit("stop_app");
        rabbit("start_app");
        assertEquals(Outcome.EMPTY, dispatch.publishNext());

        try (var connection = broker.newConnection(); var channel = connection.createChannel()) {
            for (var consumer : consumers) {
                var queue = consumer.get("queue").asString();
                var actualIds = new TreeSet<String>();
                var receivedTypes = new TreeSet<String>();
                for (var delivery = channel.basicGet(queue, false);
                     delivery != null; delivery = channel.basicGet(queue, false)) {
                    var event = json.readTree(delivery.getBody());
                    var properties = delivery.getProps();
                    String eventId = event.get("eventId").asString();
                    String type = event.get("eventType").asString();
                    assertTrue(actualIds.add(eventId), "Duplicate broker delivery for " + eventId);
                    assertEquals(UUID.fromString(eventId).toString(), eventId);
                    receivedTypes.add(type);
                    assertEquals(eventId, properties.getMessageId());
                    assertEquals(type, properties.getType());
                    assertEquals(type, delivery.getEnvelope().getRoutingKey());
                    assertEquals(exchange, delivery.getEnvelope().getExchange());
                    assertEquals(2, properties.getDeliveryMode());
                    assertEquals("application/json", properties.getContentType());
                    assertEquals("UTF-8", properties.getContentEncoding());
                    assertEquals(manifest.get("eventVersion").asInt(), event.get("version").asInt());
                    assertEquals("training-service", event.get("source").asString());
                    assertNotNull(Instant.parse(event.get("occurredAt").asString()));
                    assertEquals(owner, event.get("data").get("userId").asString());
                    if (id.equals(eventId)) {
                        assertEquals(original, new String(delivery.getBody(), StandardCharsets.UTF_8));
                    }
                    if (type.equals("training.completed")) {
                        var result = event.get("data").get("exercises").get(0);
                        assertEquals("Elevación lateral", result.get("name").asString());
                        assertEquals(2, result.get("targetSets").asInt());
                    }
                    channel.basicAck(delivery.getEnvelope().getDeliveryTag(), false);
                }

                if (queue.equals("gamification-service.events")) {
                    assertEquals(1, actualIds.size());
                    assertEquals(Set.of("training.completed"), receivedTypes);
                } else {
                    assertEquals(7, actualIds.size());
                    assertTrue(actualIds.contains(id));
                    assertEquals(Set.of("training.scheduled", "training.rescheduled", "training.paused",
                        "training.resumed", "training.completed", "training.cancelled"), receivedTypes);
                }
            }
        }
    }

    private int count(String sql) {
        return db.queryForObject(sql, Integer.class);
    }

    private Instant nextAttempt(String id) {
        return db.queryForObject("select next_attempt_at from training_outbox where event_id=?",
            (rs, row) -> rs.getTimestamp(1).toInstant(), id);
    }

    private String state(String id) {
        return db.queryForObject("select last_error from training_outbox where event_id=?", String.class, id);
    }

    private void waitUntilDue(String id) throws InterruptedException {
        long millis = Duration.between(clock.instant(), nextAttempt(id)).toMillis() + 25;
        assertTrue(millis <= 5000, "Espera inesperada: " + millis);
        if (millis > 0) {
            Thread.sleep(millis);
        }
    }

    private static void rabbit(String command) throws IOException, InterruptedException {
        var process = new ProcessBuilder("docker", "exec", env("TRAINING_IT_RABBIT_CONTAINER"),
            "rabbitmqctl", "-q", command).inheritIO().start();
        if (!process.waitFor(40, TimeUnit.SECONDS)) {
            process.destroyForcibly();
            fail("RabbitMQ no respondió a " + command);
        }
        assertEquals(0, process.exitValue(), command);
    }

    private static String env(String key) {
        var value = System.getenv(key);
        if (value == null || value.isBlank()) {
            throw new IllegalStateException("Ejecuta backend/services/training-service/scripts/verify-outbox.ps1: " + key);
        }
        return value;
    }
}
