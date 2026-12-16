package com.level_and_lift.project.core.rpg_engine;

import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class PlayerStatsTest {

    @Test
    void completeRoutine_WithPersonalRecord_ShouldGrantBonusXp() {
        PlayerStats player = new PlayerStats(1, 0, 100);

        int baseXp = 1000;
        boolean isPersonalRecord = true;
        player.completeRoutine(baseXp, isPersonalRecord);

        assertEquals(2, player.getLevel());
        assertEquals(500, player.getXp());
        assertEquals(100, player.getHp()); // HP se restaura al subir de nivel
    }

    @Test
    void completeRoutine_WithoutPersonalRecord_ShouldGrantBaseXpOnly() {
        PlayerStats player = new PlayerStats(2, 500, 100);

        player.completeRoutine(1000, false);

        assertEquals(2, player.getLevel());
        assertEquals(1500, player.getXp());
    }

    @Test
    void applyInactivityPenalty_ShouldDecreaseHp_And_TriggerExhaustedState() {
        PlayerStats player = new PlayerStats(5, 200, 10);

        player.applyInactivityPenalty();

        assertEquals(0, player.getHp());
        assertTrue(player.isExhausted());
    }

    @Test
    void completeRoutine_WhenExhausted_ShouldThrowException() {
        PlayerStats player = new PlayerStats(3, 100, 0);

        Exception exception = assertThrows(IllegalStateException.class, () -> {
            player.completeRoutine(1000, false);
        });

        assertTrue(exception.getMessage().contains("Estado crítico: 0 HP"));
    }
}