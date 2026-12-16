package com.level_and_lift.project.adapters.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import java.util.Optional;

@Repository
public interface SpringDataAuthUserRepository extends JpaRepository<AuthUserJpaEntity, String> {
    Optional<AuthUserJpaEntity> findByUsername(String username);
}