package com.level_and_lift.gateway;

import java.time.Duration;
import java.util.List;
import java.util.Map;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.cloud.gateway.route.RouteLocator;
import org.springframework.cloud.gateway.route.builder.RouteLocatorBuilder;
import org.springframework.context.annotation.Bean;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.reactive.CorsWebFilter;
import org.springframework.web.cors.reactive.UrlBasedCorsConfigurationSource;

@SpringBootApplication
@EnableConfigurationProperties(GatewayApplication.Settings.class)
@RestController
public class GatewayApplication {
    public static void main(String[] args) {
        SpringApplication.run(GatewayApplication.class, args);
    }

    enum Mode { LEGACY, SERVICES }

    @ConfigurationProperties("gateway")
    record Settings(Mode mode, String legacy, String auth, String training,
                    String gamification, String progress, String ai, String notification,
                    Duration validationTimeout) {
        String target(String service) {
            return mode == Mode.LEGACY ? legacy : service;
        }
    }

    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("status", "UP");
    }

    @Bean
    CorsWebFilter cors() {
        var cors = new CorsConfiguration();
        cors.setAllowedOriginPatterns(List.of("http://localhost:[*]", "http://127.0.0.1:[*]"));
        cors.setAllowedMethods(List.of("GET", "POST", "PUT", "DELETE", "OPTIONS"));
        cors.setAllowedHeaders(List.of("Authorization", "Content-Type"));
        var source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/api/**", cors);
        return new CorsWebFilter(source);
    }

    @Bean
    RouteLocator routes(RouteLocatorBuilder builder, Settings config) {
        var routes = builder.routes()
            .route("public-auth", r -> r.method("POST").and().path("/api/auth/login", "/api/auth/register")
                .uri(config.target(config.auth())))
            .route("logout", r -> r.method("POST").and().path("/api/auth/logout").uri(config.target(config.auth())))
            .route("athlete-profile", r -> r.method("GET", "PUT").and().path("/api/athlete/profile").uri(config.target(config.training())))
            .route("list", r -> r.method("GET").and().path("/api/quests").uri(config.target(config.training())))
            .route("schedule", r -> r.method("POST").and().path("/api/quests", "/api/quests/complete",
                "/api/planning/schedule", "/api/planning/copy-week", "/api/planning/pause", "/api/planning/resume")
                .uri(config.target(config.training())))
            .route("update", r -> r.method("PUT").and().path("/api/planning/session",
                "/api/quests/{questId}/exercises/{exerciseId}").uri(config.target(config.training())))
            .route("stats", r -> r.method("GET").and().path("/api/player/stats", "/api/player/achievements", "/api/player/rewards").uri(config.target(config.gamification())))
            .route("recover", r -> r.method("POST").and().path("/api/player/recover").uri(config.target(config.gamification())))
            .route("progress", r -> r.method("GET").and().path("/api/progression", "/api/progression/analytics").uri(config.target(config.progress())))
            .route("recommendation", r -> r.method("POST").and().path("/api/progression/recommendation")
                .metadata("response-timeout", 32000).uri(config.target(config.ai())))
            .route("chat", r -> r.method("POST").and().path("/api/ai/chat")
                .metadata("response-timeout", 100000).uri(config.target(config.ai())))
            .route("inbox", r -> r.method("GET").and().path("/api/notifications", "/api/notifications/unread-count", "/api/notifications/preferences").uri(config.target(config.notification())))
            .route("notification-preferences", r -> r.method("PUT").and().path("/api/notifications/preferences")
                .uri(config.target(config.notification())))
            .route("read", r -> r.method("PUT").and().path("/api/notifications/{id}/read")
                .uri(config.target(config.notification())));
        if (config.mode() == Mode.SERVICES) {
            routes.route("ai-routine-draft", r -> r.method("POST").and().path("/api/ai/routine-draft")
                .metadata("response-timeout", 105000).uri(config.ai()));
            routes.route("templates", r -> r.method("GET", "POST").and().path("/api/routine-templates").uri(config.training()));
            routes.route("template", r -> r.method("GET", "PUT").and().path("/api/routine-templates/{id}").uri(config.training()));
            routes.route("schedule-template", r -> r.method("POST").and()
                .path("/api/routine-templates/{id}/schedule").uri(config.training()));
            routes.route("exercise-catalog", r -> r.method("GET").and().path("/api/exercises").uri(config.training()));
            routes.route("ai-conversations", r -> r.method("GET").and()
                .path("/api/ai/conversations", "/api/ai/conversations/{id}").uri(config.ai()));
            routes.route("ai-delete-conversation", r -> r.method("DELETE").and()
                .path("/api/ai/conversations/{id}").uri(config.ai()));
        }
        return routes.build();
    }
}
