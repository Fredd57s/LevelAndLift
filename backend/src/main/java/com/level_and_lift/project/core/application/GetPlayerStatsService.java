package com.level_and_lift.project.core.application;
import com.level_and_lift.project.core.rpg_engine.PlayerStats;
import com.level_and_lift.project.ports.inbound.GetPlayerStatsUseCase;
import com.level_and_lift.project.ports.outbound.PlayerRepositoryPort;
public class GetPlayerStatsService implements GetPlayerStatsUseCase {
    private final PlayerRepositoryPort repository;
    public GetPlayerStatsService(PlayerRepositoryPort repository) { this.repository = repository; }
    public PlayerStats execute(String userId) {
        if (userId == null || userId.isBlank()) throw new IllegalArgumentException("Usuario requerido");
        return repository.findByUserId(userId).orElseThrow(() -> new IllegalArgumentException("Jugador no encontrado"));
    }
}
