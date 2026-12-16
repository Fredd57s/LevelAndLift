package com.level_and_lift.project.ports.inbound;

public interface CompleteRoutineUseCase {
    void execute(String userId, String questId, boolean isPersonalRecord);
}