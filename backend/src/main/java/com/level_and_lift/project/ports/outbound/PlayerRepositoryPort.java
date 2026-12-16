package com.level_and_lift.project.ports.outbound;

import com.level_and_lift.project.core.rpg_engine.PlayerStats;
import java.util.Optional;

public interface PlayerRepositoryPort {
    Optional<PlayerStats> findByUserId(String userId);
    void save(String userId, PlayerStats stats);
}