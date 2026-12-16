package com.level_and_lift.game.ports.inbound;
import com.level_and_lift.game.core.Model.*;
public interface Gamification {
    Player stats(String userId);
    Player recover(String userId);
    Reservation reserve(String userId,String questId);
    void release(String userId,String questId);
    void consume(Event event);
}
