package com.level_and_lift.project.adapters.api;

public record CompleteQuestRequest(
        String userId,
        String questId,
        Boolean isPersonalRecord
) {}
