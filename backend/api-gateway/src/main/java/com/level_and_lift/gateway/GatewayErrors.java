package com.level_and_lift.gateway;

import java.nio.charset.StandardCharsets;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.server.ServerWebExchange;
import org.springframework.web.server.WebExceptionHandler;
import reactor.core.publisher.Mono;

@Component
@Order(-2)
class GatewayErrors implements WebExceptionHandler {
    @Override
    public Mono<Void> handle(ServerWebExchange exchange, Throwable error) {
        var response = exchange.getResponse();
        if (response.isCommitted()) return Mono.error(error);
        var status = error instanceof ResponseStatusException ex
            ? ex.getStatusCode() : HttpStatus.SERVICE_UNAVAILABLE;
        String message = switch (status.value()) {
            case 401 -> "Sesión requerida o expirada";
            case 404 -> "Ruta no disponible";
            case 405 -> "Método no permitido";
            case 504 -> "Se agotó el tiempo de espera";
            default -> status.is4xxClientError() ? "Solicitud inválida" : "Servicio no disponible";
        };
        byte[] json = ("{\"message\":\"" + message + "\"}").getBytes(StandardCharsets.UTF_8);
        response.setStatusCode(status);
        response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
        return response.writeWith(Mono.just(response.bufferFactory().wrap(json)));
    }
}
