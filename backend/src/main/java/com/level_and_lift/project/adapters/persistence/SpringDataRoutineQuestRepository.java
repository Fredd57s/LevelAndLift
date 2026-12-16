package com.level_and_lift.project.adapters.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface SpringDataRoutineQuestRepository extends JpaRepository<RoutineQuestJpaEntity, String> {
    @org.springframework.data.jpa.repository.Lock(jakarta.persistence.LockModeType.PESSIMISTIC_WRITE)
    java.util.List<RoutineQuestJpaEntity> findAllByOwnerId(String ownerId);
}