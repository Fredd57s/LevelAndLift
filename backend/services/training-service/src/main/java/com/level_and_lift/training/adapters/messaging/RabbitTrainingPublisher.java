package com.level_and_lift.training.adapters.messaging;

import com.level_and_lift.training.ports.outbound.TrainingEventPublisher;
import com.rabbitmq.client.AMQP;
import com.rabbitmq.client.Connection;
import com.rabbitmq.client.ConnectionFactory;
import com.rabbitmq.client.ShutdownSignalException;
import jakarta.annotation.PreDestroy;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicBoolean;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class RabbitTrainingPublisher implements TrainingEventPublisher {
    private final ConnectionFactory factory = new ConnectionFactory();
    private final String exchange;
    private Connection connection;

    public RabbitTrainingPublisher(
            @Value("${RABBITMQ_HOST:localhost}") String host,
            @Value("${RABBITMQ_PORT:5672}") int port,
            @Value("${RABBITMQ_USER:guest}") String username,
            @Value("${RABBITMQ_PASSWORD:guest}") String password,
            @Value("${RABBITMQ_VHOST:levelandlift}") String vhost,
            @Value("${RABBITMQ_EXCHANGE:levelandlift.events}") String exchange) {
        factory.setHost(host);
        factory.setPort(port);
        factory.setUsername(username);
        factory.setPassword(password);
        factory.setVirtualHost(vhost);
        factory.setConnectionTimeout(2500);
        factory.setHandshakeTimeout(3000);
        factory.setChannelRpcTimeout(4000);
        factory.setRequestedHeartbeat(10);
        factory.setAutomaticRecoveryEnabled(false);
        this.exchange = exchange;
    }

    @Override
    public synchronized void publish(Event event) throws PublicationFailed, InterruptedException {
        byte[] body = event.body().getBytes(StandardCharsets.UTF_8);
        if (body.length > MAX_BODY_BYTES) {
            throw new PublicationFailed(Reason.PAYLOAD_TOO_LARGE);
        }

        try {
            if (connection == null || !connection.isOpen()) {
                connection = factory.newConnection("training-outbox");
            }
            try (var channel = connection.createChannel()) {
                if (channel == null) {
                    throw new PublicationFailed(Reason.BROKER_UNAVAILABLE);
                }
                channel.confirmSelect();
                var returned = new AtomicBoolean();
                channel.addReturnListener(delivery -> returned.set(true));
                var properties = new AMQP.BasicProperties.Builder()
                    .messageId(event.id())
                    .type(event.type())
                    .contentType("application/json")
                    .contentEncoding("UTF-8")
                    .deliveryMode(2)
                    .build();

                channel.basicPublish(exchange, event.type(), true, properties, body);
                // RabbitMQ sends basic.return before the confirm for an unroutable message.
                channel.waitForConfirmsOrDie(4000);
                if (returned.get()) {
                    throw new PublicationFailed(Reason.UNROUTABLE);
                }
            }
        } catch (IOException | TimeoutException | ShutdownSignalException failure) {
            close();
            throw new PublicationFailed(Reason.BROKER_UNAVAILABLE);
        } catch (InterruptedException interrupted) {
            close();
            throw interrupted;
        }
    }

    @PreDestroy
    public synchronized void close() {
        if (connection != null) {
            connection.abort(1000);
            connection = null;
        }
    }
}
