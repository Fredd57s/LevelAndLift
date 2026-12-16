package com.level_and_lift.project.adapters.persistence;

import com.level_and_lift.project.core.planning.TrainingPause;
import jakarta.persistence.*;
import java.time.LocalDate;

@Entity @Table(name="training_pauses",indexes=@Index(name="idx_pause_owner",columnList="owner_id"))
public class TrainingPauseJpaEntity {
    @Id String id;
    @Column(name="owner_id",nullable=false) String ownerId;
    LocalDate startDate;
    LocalDate endDate;
    String reason;
    protected TrainingPauseJpaEntity() {}
    TrainingPauseJpaEntity(TrainingPause p){id=p.id();ownerId=p.ownerId();startDate=p.start();endDate=p.end();reason=p.reason();}
    TrainingPause domain(){return new TrainingPause(id,ownerId,startDate,endDate,reason);}
}
