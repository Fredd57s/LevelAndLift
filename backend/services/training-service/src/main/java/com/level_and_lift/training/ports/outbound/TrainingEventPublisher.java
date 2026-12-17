package com.level_and_lift.training.ports.outbound;

public interface TrainingEventPublisher {
    int MAX_BODY_BYTES = 1024 * 1024;

    record Event(String id, String type, String body) {}

    enum Reason { UNROUTABLE, BROKER_UNAVAILABLE, PAYLOAD_TOO_LARGE }

    final class PublicationFailed extends Exception {
        private final Reason reason;

        public PublicationFailed(Reason reason) {
            super(reason.name());
            this.reason = reason;
        }

        public Reason reason() {
            return reason;
        }
    }

    void publish(Event event) throws PublicationFailed, InterruptedException;
}
