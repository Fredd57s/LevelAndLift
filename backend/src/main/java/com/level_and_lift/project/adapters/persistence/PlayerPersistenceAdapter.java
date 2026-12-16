package com.level_and_lift.project.adapters.persistence;
import com.level_and_lift.project.core.rpg_engine.PlayerStats;
import com.level_and_lift.project.ports.outbound.PlayerRepositoryPort;
import org.springframework.context.annotation.Primary;
import org.springframework.stereotype.Component;
import java.util.Optional;
@Component @Primary
public class PlayerPersistenceAdapter implements PlayerRepositoryPort {
    private final SpringDataPlayerRepository repository;
    public PlayerPersistenceAdapter(SpringDataPlayerRepository repository){this.repository=repository;}
    public Optional<PlayerStats> findByUserId(String id){return repository.findById(id).map(e -> {
        var stats=new PlayerStats(e.getPlayerLevel(),e.getCurrentXp(),e.getCurrentHp());
        stats.restoreRecoveryDate(e.getLastRecoveryDate());stats.restoreProgression(e.getRank(),e.getTotalPersonalRecords(),e.getStreakDays(),e.getLastWorkoutDate());return stats;
    });}
    public void save(String id,PlayerStats stats){
        var e=new PlayerJpaEntity(id,stats.getLevel(),stats.getXp(),stats.getHp());e.setProgression(stats);repository.save(e);
    }
}
