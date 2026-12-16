package com.level_and_lift.project.adapters.notifications;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
public interface InboxRepository extends JpaRepository<InboxMessage,String>{List<InboxMessage> findTop100ByOwnerIdOrderByCreatedAtDesc(String ownerId);}
