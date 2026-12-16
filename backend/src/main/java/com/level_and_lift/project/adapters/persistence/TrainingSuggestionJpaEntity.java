package com.level_and_lift.project.adapters.persistence;
import com.level_and_lift.project.core.progression.TrainingSuggestion;
import jakarta.persistence.*;
import java.time.Instant;
@Entity @Table(name="training_suggestions",indexes=@Index(name="idx_suggestion_owner_date",columnList="owner_id,created_at"))
public class TrainingSuggestionJpaEntity {
    @Id String id;
    @Column(name="owner_id",nullable=false) String ownerId;
    String questId;
    @Column(length=64) String fingerprint;
    String title;
    @Column(columnDefinition="text") String recommendation;
    @Column(name="created_at") Instant createdAt;
    protected TrainingSuggestionJpaEntity() {}
    TrainingSuggestionJpaEntity(TrainingSuggestion s){id=s.id();ownerId=s.ownerId();questId=s.questId();fingerprint=s.fingerprint();title=s.title();recommendation=s.recommendation();createdAt=s.createdAt();}
    TrainingSuggestion domain(){return new TrainingSuggestion(id,ownerId,questId,fingerprint,title,recommendation,createdAt);}
}
