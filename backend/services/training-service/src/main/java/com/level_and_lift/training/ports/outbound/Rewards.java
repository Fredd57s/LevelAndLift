package com.level_and_lift.training.ports.outbound;

public interface Rewards {
    void reserve(String owner,String questId);
    void release(String owner,String questId);
}
