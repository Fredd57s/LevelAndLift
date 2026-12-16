package com.level_and_lift.project.adapters.persistence;

import com.level_and_lift.project.core.planning.TrainingPlan;
import jakarta.persistence.*;
import java.time.LocalDate;

@Entity @Table(name="training_plans",uniqueConstraints=@UniqueConstraint(name="uq_plan_request",columnNames={"owner_id","request_key"}))
public class TrainingPlanJpaEntity {
    @Id String id;
    @Column(name="owner_id",nullable=false) String ownerId;
    @Column(name="request_key",nullable=false,length=100) String requestKey;
    @Column(nullable=false,length=64) String fingerprint;
    LocalDate startDate;
    LocalDate endDate;
    int intervalWeeks;
    String weekdays;
    protected TrainingPlanJpaEntity() {}
    TrainingPlanJpaEntity(TrainingPlan p) {
        id=p.id();ownerId=p.ownerId();requestKey=p.requestKey();fingerprint=p.fingerprint();
        startDate=p.start();endDate=p.end();intervalWeeks=p.intervalWeeks();weekdays=p.weekdays();
    }
    TrainingPlan domain(){return new TrainingPlan(id,ownerId,requestKey,fingerprint,startDate,endDate,intervalWeeks,weekdays);}
}
