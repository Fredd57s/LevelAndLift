package com.level_and_lift.project.ports.outbound;

public interface AiRecommendationPort {
    String requestWorkoutVariation(String userId, String exerciseId);
    default String requestSuggestion(String userId,String context){return requestWorkoutVariation(userId,context);}
    default boolean isAvailable(){return true;}
}
