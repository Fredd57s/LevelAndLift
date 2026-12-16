package com.level_and_lift.gateway;

import java.util.UUID;
import java.util.concurrent.TimeoutException;
import org.springframework.cloud.gateway.filter.GatewayFilterChain;
import org.springframework.cloud.gateway.filter.GlobalFilter;
import org.springframework.cloud.gateway.route.Route;
import org.springframework.cloud.gateway.support.ServerWebExchangeUtils;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.server.ServerWebExchange;
import reactor.core.publisher.Mono;

@Component
class SessionFilter implements GlobalFilter {
    private final GatewayApplication.Settings settings;
    private final WebClient auth;

    SessionFilter(GatewayApplication.Settings settings) {
        this.settings = settings;
        this.auth = WebClient.create(settings.auth());
    }

    record Identity(UUID userId, String username) {}

    @Override
    public Mono<Void> filter(ServerWebExchange exchange, GatewayFilterChain chain) {
        var request = exchange.getRequest().mutate()
            .headers(headers -> headers.remove("X-User-Id")).build();
        var clean = exchange.mutate().request(request).build();
        Route route = exchange.getRequiredAttribute(ServerWebExchangeUtils.GATEWAY_ROUTE_ATTR);
        if (settings.mode() == GatewayApplication.Mode.LEGACY || "public-auth".equals(route.getId())) {
            return chain.filter(clean);
        }

        var values = request.getHeaders().get(HttpHeaders.AUTHORIZATION);
        if (values == null || values.size() != 1 || !values.getFirst().matches("Bearer [^,\\s]+")) {
            return Mono.error(new ResponseStatusException(HttpStatus.UNAUTHORIZED));
        }

        return auth.get().uri("/internal/auth/validate")
            .header(HttpHeaders.AUTHORIZATION, values.getFirst())
            .exchangeToMono(response -> switch (response.statusCode().value()) {
                case 200 -> response.bodyToMono(Identity.class);
                case 401 -> Mono.error(new ResponseStatusException(HttpStatus.UNAUTHORIZED));
                default -> Mono.error(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE));
            })
            .filter(identity -> identity.userId() != null && identity.username() != null && !identity.username().isBlank())
            .switchIfEmpty(Mono.error(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE)))
            .timeout(settings.validationTimeout())
            .onErrorMap(TimeoutException.class, e -> new ResponseStatusException(HttpStatus.GATEWAY_TIMEOUT))
            .onErrorMap(e -> !(e instanceof ResponseStatusException),
                e -> new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE))
            .flatMap(identity -> chain.filter(clean));
    }
}
