package com.level_and_lift.project.adapters.persistence;
import com.level_and_lift.project.core.routine_planner.RoutineQuest;
import com.level_and_lift.project.ports.outbound.RoutineQuestRepositoryPort;
import org.springframework.stereotype.Component;
import java.util.Optional;
@Component
public class RoutineQuestPersistenceAdapter implements RoutineQuestRepositoryPort {
    private final SpringDataRoutineQuestRepository repository;
    private final jakarta.persistence.EntityManager em;
    public RoutineQuestPersistenceAdapter(SpringDataRoutineQuestRepository repository,jakarta.persistence.EntityManager em) { this.repository=repository;this.em=em; }
    @org.springframework.transaction.annotation.Transactional
    public void saveNewSessions(java.util.List<RoutineQuest> sessions) {
        for(var q:sessions) {
            var e=new RoutineQuestJpaEntity(q.getQuestId(),q.getTitle(),q.getBaseXpReward());
            e.setOwnerId(q.getOwnerId());e.setPlanId(q.getPlanId());e.setScheduledDate(q.getScheduledDate());
            e.setOriginalScheduledDate(q.getOriginalScheduledDate());e.setStatus(q.getStatus());
            e.getExercises().addAll(q.getExercises().stream().map(ExerciseJpaValue::new).toList());
            em.persist(e);
        }
    }
    @org.springframework.transaction.annotation.Transactional(readOnly=true)
    public Optional<RoutineQuest> findById(String id) {
        return repository.findById(id).map(e -> {
            RoutineQuest q=new RoutineQuest(e.getId(), e.getName(), e.getExercises().stream().map(ExerciseJpaValue::toDomain).toList(), e.getBaseXp());
            q.setPlanId(e.getPlanId());q.setOriginalScheduledDate(e.getOriginalScheduledDate());q.setCompletedAt(e.getCompletedAt()); q.setScheduledDate(e.getScheduledDate());q.setInactivityReviewed(e.isInactivityReviewed());q.setOwnerId(e.getOwnerId()); q.setStatus(e.getStatus()); return q;
        });
    }
    @org.springframework.transaction.annotation.Transactional
    public java.util.List<RoutineQuest> findByOwnerId(String ownerId) {
        return repository.findAllByOwnerId(ownerId).stream().map(this::toDomain).toList();
    }
    private RoutineQuest toDomain(RoutineQuestJpaEntity e) {
        var q=new RoutineQuest(e.getId(),e.getName(),e.getExercises().stream().map(ExerciseJpaValue::toDomain).toList(),e.getBaseXp());
        q.setPlanId(e.getPlanId());q.setOriginalScheduledDate(e.getOriginalScheduledDate());q.setScheduledDate(e.getScheduledDate());q.setInactivityReviewed(e.isInactivityReviewed());q.setOwnerId(e.getOwnerId());q.setCompletedAt(e.getCompletedAt());q.setStatus(e.getStatus());return q;
    }
    public java.util.List<RoutineQuest> findAll() { return repository.findAll().stream().map(e -> findById(e.getId()).orElseThrow()).toList(); }
    @org.springframework.transaction.annotation.Transactional
    public void save(RoutineQuest q) {
        RoutineQuestJpaEntity e=repository.findById(q.getQuestId()).orElseGet(() -> new RoutineQuestJpaEntity(q.getQuestId(),q.getTitle(),q.getBaseXpReward()));
        e.setName(q.getTitle());e.setPlanId(q.getPlanId());e.setOriginalScheduledDate(q.getOriginalScheduledDate());
        e.setCompletedAt(q.getCompletedAt()); e.setScheduledDate(q.getScheduledDate());e.setInactivityReviewed(q.isInactivityReviewed());e.setOwnerId(q.getOwnerId()); e.setStatus(q.getStatus());
        // Hibernate owns this mutable collection. Never replace it with Stream.toList().
        e.getExercises().clear();
        e.getExercises().addAll(q.getExercises().stream().map(ExerciseJpaValue::new).toList());
        repository.save(e);
    }
}
