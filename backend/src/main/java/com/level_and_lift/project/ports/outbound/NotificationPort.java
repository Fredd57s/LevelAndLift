package com.level_and_lift.project.ports.outbound;

public interface NotificationPort {
    void sendAlert(String userId, String message);
}