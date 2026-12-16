package com.level_and_lift.project;
import org.springframework.web.reactive.function.client.WebClient;
import com.level_and_lift.project.core.application.CompleteRoutineService;
import com.level_and_lift.project.core.routine_planner.RoutinePlannerService;
import com.level_and_lift.project.core.rpg_engine.RpgDomainService;
import com.level_and_lift.project.ports.inbound.CompleteRoutineUseCase;
import com.level_and_lift.project.ports.outbound.AiRecommendationPort;
import com.level_and_lift.project.ports.outbound.PlayerRepositoryPort;
import com.level_and_lift.project.ports.outbound.RoutineQuestRepositoryPort;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class HexagonalConfig {
    @Bean
    public com.level_and_lift.project.ports.inbound.ProgressionUseCase progression(
        RoutineQuestRepositoryPort quests,com.level_and_lift.project.ports.outbound.PlanningRepositoryPort plans,
        com.level_and_lift.project.ports.outbound.SuggestionRepositoryPort suggestions,AiRecommendationPort ai,java.time.Clock clock) {
        return new com.level_and_lift.project.core.application.ProgressionService(quests,plans,suggestions,ai,clock);
    }
    @Bean public java.time.Clock businessClock(@org.springframework.beans.factory.annotation.Value("${app.time-zone:America/Guayaquil}") String zone) { return java.time.Clock.system(java.time.ZoneId.of(zone)); }

    @Bean
    public com.level_and_lift.project.ports.inbound.CreateQuestUseCase createQuestUseCase(RoutineQuestRepositoryPort repository,java.time.Clock clock,
        com.level_and_lift.project.ports.outbound.PlanningRepositoryPort plans,org.springframework.transaction.PlatformTransactionManager manager,jakarta.persistence.EntityManager em) {
        var service=new com.level_and_lift.project.core.application.CreateQuestService(repository,clock,plans);
        var tx=new org.springframework.transaction.support.TransactionTemplate(manager);
        tx.setTimeout(15);
        return (owner,title,targets,date) -> tx.execute(status -> {
            em.find(com.level_and_lift.project.adapters.persistence.PlayerJpaEntity.class,owner,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE,java.util.Map.of("jakarta.persistence.lock.timeout",5000));
            return service.execute(owner,title,targets,date);
        });
    }

    @Bean
    public com.level_and_lift.project.ports.inbound.ListQuestsUseCase listQuestsUseCase(RoutineQuestRepositoryPort repository) { return repository::findByOwnerId; }

    @Bean
    public com.level_and_lift.project.ports.inbound.RecordExerciseUseCase recordExerciseUseCase(RoutineQuestRepositoryPort repository, org.springframework.transaction.PlatformTransactionManager manager, jakarta.persistence.EntityManager em) {
        var service=new com.level_and_lift.project.core.application.RecordExerciseService(repository);
        var tx=new org.springframework.transaction.support.TransactionTemplate(manager);
        tx.setTimeout(8);
        return (questId,exerciseId,sets,reps,weight) -> tx.executeWithoutResult(status -> {
            em.find(com.level_and_lift.project.adapters.persistence.RoutineQuestJpaEntity.class,questId,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE,java.util.Map.of("jakarta.persistence.lock.timeout",5000));
            service.execute(questId,exerciseId,sets,reps,weight);
        });
    }

    @Bean
    public com.level_and_lift.project.ports.inbound.GetPlayerStatsUseCase getPlayerStatsUseCase(PlayerRepositoryPort repository,RoutineQuestRepositoryPort quests,java.time.Clock clock,org.springframework.transaction.PlatformTransactionManager manager,jakarta.persistence.EntityManager em) {
        var tx=new org.springframework.transaction.support.TransactionTemplate(manager);
        return userId -> tx.execute(status -> {
            em.find(com.level_and_lift.project.adapters.persistence.PlayerJpaEntity.class,userId,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
            var stats=new com.level_and_lift.project.core.application.GetPlayerStatsService(repository).execute(userId);
            new com.level_and_lift.project.core.application.ReviewInactivityService(quests,clock).review(userId,stats);
            repository.save(userId,stats);return stats;
        });
    }


    @Bean
    public RpgDomainService rpgDomainService() {
        return new RpgDomainService();
    }

    @Bean
    public RoutinePlannerService routinePlannerService() {
        return new RoutinePlannerService();
    }

    @Bean
    public WebClient.Builder webClientBuilder() {
        return WebClient.builder();
    }

    @Bean
    public CompleteRoutineUseCase completeRoutineUseCase(
            PlayerRepositoryPort playerRepository,
            RoutineQuestRepositoryPort questRepository,
            AiRecommendationPort aiRecommendationPort,
            RpgDomainService rpgDomainService,
            RoutinePlannerService routinePlannerService,
            org.springframework.transaction.PlatformTransactionManager manager, jakarta.persistence.EntityManager em, java.time.Clock clock, com.level_and_lift.project.ports.outbound.NotificationPort notifications) {

        var service = new CompleteRoutineService(
                playerRepository,
                questRepository,
                aiRecommendationPort,
                rpgDomainService,
                routinePlannerService, clock
        );
        var tx=new org.springframework.transaction.support.TransactionTemplate(manager);
        return (userId,questId,record) -> tx.executeWithoutResult(status -> {
            em.find(com.level_and_lift.project.adapters.persistence.PlayerJpaEntity.class,userId,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
            em.find(com.level_and_lift.project.adapters.persistence.RoutineQuestJpaEntity.class,questId,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
            service.execute(userId,questId,record);
            notifications.sendAlert(userId,"Mision completada: tu progreso ya fue actualizado.");
        });
    }
}
