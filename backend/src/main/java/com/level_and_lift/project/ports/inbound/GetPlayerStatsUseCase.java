package com.level_and_lift.project.ports.inbound;

import com.level_and_lift.project.core.rpg_engine.PlayerStats;

public interface GetPlayerStatsUseCase {
    PlayerStats execute(String userId);
}