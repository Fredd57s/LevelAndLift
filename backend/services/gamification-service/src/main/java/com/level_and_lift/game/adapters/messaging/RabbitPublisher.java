package com.level_and_lift.game.adapters.messaging;
import com.level_and_lift.game.core.Model.Outgoing;
import com.level_and_lift.game.ports.outbound.EventPublisher;
import com.rabbitmq.client.*;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;
import java.util.Map;
@Component
public class RabbitPublisher implements EventPublisher {
    private final Broker broker;private final ObjectMapper json;
    public RabbitPublisher(Broker broker,ObjectMapper json){this.broker=broker;this.json=json;}
    public void publish(Outgoing e)throws Exception{
        try(var connection=broker.open();var channel=connection.createChannel()){
            channel.exchangeDeclare(broker.exchange,"topic",true);
            var body=json.writeValueAsBytes(Map.of("eventId",e.eventId(),"eventType",e.eventType(),"version",1,"occurredAt",e.occurredAt().toString(),"source","gamification-service","data",e.data()));
            broker.confirmed(channel,broker.exchange,e.eventType(),new AMQP.BasicProperties.Builder().deliveryMode(2).contentType("application/json").contentEncoding("UTF-8").messageId(e.eventId()).type(e.eventType()).build(),body);
        }
    }
}
