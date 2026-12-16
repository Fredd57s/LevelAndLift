package com.level_and_lift.project.adapters.persistence;

import com.level_and_lift.project.core.planning.*;
import com.level_and_lift.project.ports.outbound.PlanningRepositoryPort;
import jakarta.persistence.EntityManager;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import java.util.*;

@Component @Transactional
public class PlanningPersistenceAdapter implements PlanningRepositoryPort {
    private final EntityManager em;
    public PlanningPersistenceAdapter(EntityManager em){this.em=em;}
    public Optional<TrainingPlan> findPlan(String owner,String key){return em.createQuery("from TrainingPlanJpaEntity where ownerId=:o and requestKey=:k",TrainingPlanJpaEntity.class).setParameter("o",owner).setParameter("k",key).getResultStream().findFirst().map(TrainingPlanJpaEntity::domain);}
    public void savePlan(TrainingPlan plan){em.persist(new TrainingPlanJpaEntity(plan));}
    public List<TrainingPause> pauses(String owner){return em.createQuery("from TrainingPauseJpaEntity where ownerId=:o order by startDate",TrainingPauseJpaEntity.class).setParameter("o",owner).getResultList().stream().map(TrainingPauseJpaEntity::domain).toList();}
    public void savePause(TrainingPause pause){em.merge(new TrainingPauseJpaEntity(pause));}
}
