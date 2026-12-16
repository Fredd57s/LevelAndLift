package com.level_and_lift.project.adapters.persistence;

import com.level_and_lift.project.core.application.TrainingPlanningService;
import com.level_and_lift.project.ports.inbound.TrainingPlanningUseCase;
import com.level_and_lift.project.ports.outbound.*;
import jakarta.persistence.*;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import java.time.Clock;
import java.util.Map;

/** Serializes planning changes per athlete and commits all generated sessions atomically. */
@Component
public class PlanningTransactionAdapter implements TrainingPlanningUseCase {
    private final TrainingPlanningService service;
    private final EntityManager em;
    public PlanningTransactionAdapter(RoutineQuestRepositoryPort quests,PlanningRepositoryPort plans,Clock clock,EntityManager em) {
        service=new TrainingPlanningService(quests,plans,clock);this.em=em;
    }
    @Transactional(timeout=20)
    public Object execute(String owner,Command command) {
        if(em.find(PlayerJpaEntity.class,owner,LockModeType.PESSIMISTIC_WRITE,Map.of("jakarta.persistence.lock.timeout",5000))==null)
            throw new IllegalArgumentException("Jugador no encontrado");
        // Same lock order as completion: player first, then sessions. A recording PUT
        // locks one session and cannot race a pause/cancellation of that session.
        if(command instanceof ChangeSession || command instanceof Pause || command instanceof Resume)
            for(var id:em.createQuery("select q.id from RoutineQuestJpaEntity q where q.ownerId=:o order by q.id",String.class).setParameter("o",owner).getResultList())
                em.find(RoutineQuestJpaEntity.class,id,LockModeType.PESSIMISTIC_WRITE,Map.of("jakarta.persistence.lock.timeout",5000));
        return service.execute(owner,command);
    }
}
