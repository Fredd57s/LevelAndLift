package com.level_and_lift.game.ports.inbound;
import com.level_and_lift.game.core.Model.*;
public interface Gamification {
    com.level_and_lift.game.core.Achievements.Summary achievements(String userId);
    Player stats(String userId);
    RewardSummary rewards(String userId);
    Player recover(String userId);
    Reservation reserve(String userId,String questId);
    void release(String userId,String questId);
    void consume(Event event);
}
