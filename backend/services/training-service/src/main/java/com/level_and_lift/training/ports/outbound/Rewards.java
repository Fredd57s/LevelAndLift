package com.level_and_lift.training.ports.outbound;

public interface Rewards {
    void reserve(String token,String questId);
    void release(String token,String questId);
}
