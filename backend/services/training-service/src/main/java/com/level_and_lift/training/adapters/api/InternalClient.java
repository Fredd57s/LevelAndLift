package com.level_and_lift.training.adapters.api;

import com.level_and_lift.training.ports.outbound.Rewards;
import org.springframework.stereotype.Component;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.client.*;
import org.springframework.http.client.SimpleClientHttpRequestFactory;

@Component
public class InternalClient implements Rewards {
    private final RestClient auth,game;

    public InternalClient(@Value("${AUTH_URL:http://auth-service:8081}") String authUrl,
                          @Value("${GAMIFICATION_URL:http://gamification-service:8083}") String gameUrl) {
        var factory=new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(1500);
        factory.setReadTimeout(3000);
        auth=RestClient.builder().requestFactory(factory).baseUrl(authUrl).build();
        game=RestClient.builder().requestFactory(factory).baseUrl(gameUrl).build();
    }

    record Identity(String userId,String username) {}
    String validate(String token) {
        if(token==null || !token.matches("(?i)Bearer [^ ]+")) throw new SessionRequired();
        try {
            var user=auth.get().uri("/internal/auth/validate").header("Authorization",token)
                .retrieve().body(Identity.class);
            if(user==null || user.userId()==null || user.userId().isBlank() ||
               user.username()==null || user.username().isBlank()) throw new RestClientException("Identidad incompleta");
            return user.userId();
        } catch(HttpClientErrorException.Unauthorized ex) { throw new SessionRequired(); }
    }

    public void reserve(String token,String id) {
        try {
            var response=game.put().uri("/internal/gamification/reservations/{id}",id)
                .header("Authorization",token).retrieve().toBodilessEntity();
            if(response.getStatusCode().value()!=204) throw new RestClientException("Sin autorización");
        } catch(HttpClientErrorException.Conflict ex) {
            throw new IllegalStateException("Necesitas recuperar salud antes del cierre");
        } catch(HttpClientErrorException.Unauthorized ex) { throw new SessionRequired(); }
    }

    public void release(String token,String id) {
        game.delete().uri("/internal/gamification/reservations/{id}",id)
            .header("Authorization",token).retrieve().toBodilessEntity();
    }

    static class SessionRequired extends RuntimeException {}
}
