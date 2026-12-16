package com.level_and_lift.auth.adapters.messaging;
import com.level_and_lift.auth.ports.outbound.EventPublisher;
import com.level_and_lift.auth.core.UserRegistered;
import com.rabbitmq.client.*;
import org.springframework.stereotype.Component;
import org.springframework.beans.factory.annotation.Value;
import tools.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;
@Component
public class RabbitEventPublisher implements EventPublisher {
    private final ConnectionFactory factory;
    private final String exchange;
    private final ObjectMapper json;
    public RabbitEventPublisher(@Value("${auth.broker.host:localhost}")String host,@Value("${auth.broker.port:5672}")int port,
        @Value("${auth.broker.username:}")String user,@Value("${auth.broker.password:}")String password,
        @Value("${auth.broker.virtual-host:levelandlift}")String vhost,@Value("${auth.broker.exchange:levelandlift.events}")String exchange,ObjectMapper json) {
        factory=new ConnectionFactory();factory.setHost(host);factory.setPort(port);factory.setUsername(user);factory.setPassword(password);factory.setVirtualHost(vhost);
        factory.setConnectionTimeout(3000);factory.setHandshakeTimeout(3000);factory.setAutomaticRecoveryEnabled(false);
        this.exchange=exchange;this.json=json;
    }
    public void publish(UserRegistered e) throws Exception {
        try (var connection=factory.newConnection();var channel=connection.createChannel()) {
            channel.exchangeDeclare(exchange,"topic",true);channel.confirmSelect();
            var returned=new AtomicBoolean();channel.addReturnListener(result -> returned.set(true));
            var envelope=Map.of("eventId",e.eventId(),"eventType","user.registered","version",1,"occurredAt",e.occurredAt().toString(),"source","auth-service","data",Map.of("userId",e.userId()));
            var properties=new AMQP.BasicProperties.Builder().contentType("application/json").contentEncoding("UTF-8").deliveryMode(2).messageId(e.eventId()).type("user.registered").build();
            channel.basicPublish(exchange,"user.registered",true,properties,json.writeValueAsString(envelope).getBytes(StandardCharsets.UTF_8));
            channel.waitForConfirmsOrDie(5000);
            if(returned.get())throw new IllegalStateException("Registration event has no bound consumer queue");
        }
    }
}
