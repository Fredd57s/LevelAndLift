package com.level_and_lift.project.adapters.notifications;
import jakarta.persistence.*;
import java.time.Instant;
@Entity @Table(name="inbox_messages",indexes=@Index(name="idx_inbox_owner",columnList="owner_id"))
public class InboxMessage {
    @Id public String id;
    @Column(name="owner_id",nullable=false) public String ownerId;
    @Column(length=4000,nullable=false) public String message;
    public Instant createdAt;
    public boolean read;
    public InboxMessage(){}
}
