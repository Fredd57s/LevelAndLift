package com.level_and_lift.project.adapters.persistence;
import com.level_and_lift.project.core.progression.TrainingSuggestion;
import com.level_and_lift.project.ports.outbound.SuggestionRepositoryPort;
import jakarta.persistence.EntityManager;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;
@Component @Transactional
public class SuggestionPersistenceAdapter implements SuggestionRepositoryPort {
    private final EntityManager em;
    public SuggestionPersistenceAdapter(EntityManager em){this.em=em;}
    public List<TrainingSuggestion> recent(String owner){return em.createQuery("from TrainingSuggestionJpaEntity where ownerId=:o order by createdAt desc",TrainingSuggestionJpaEntity.class).setParameter("o",owner).setMaxResults(100).getResultList().stream().map(TrainingSuggestionJpaEntity::domain).toList();}
    public void save(TrainingSuggestion suggestion){em.persist(new TrainingSuggestionJpaEntity(suggestion));}
}
