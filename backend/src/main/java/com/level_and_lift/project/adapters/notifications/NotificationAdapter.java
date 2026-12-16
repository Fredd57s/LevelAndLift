package com.level_and_lift.project.adapters.notifications;
import com.level_and_lift.project.ports.outbound.NotificationPort;
import org.springframework.stereotype.Component;
import java.time.Clock;
import java.util.UUID;
@Component
public class NotificationAdapter implements NotificationPort {
    private final InboxRepository repository;private final Clock clock;
    public NotificationAdapter(InboxRepository repository,Clock clock){this.repository=repository;this.clock=clock;}
    public void sendAlert(String userId,String text){var m=new InboxMessage();m.id=UUID.randomUUID().toString();m.ownerId=userId;m.message=text;m.createdAt=clock.instant();repository.save(m);}
}
