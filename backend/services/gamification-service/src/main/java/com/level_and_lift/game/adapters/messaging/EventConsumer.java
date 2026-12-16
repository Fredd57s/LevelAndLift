package com.level_and_lift.game.adapters.messaging;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.rabbitmq.client.*;
import org.springframework.stereotype.Component;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.slf4j.*;
import jakarta.annotation.PreDestroy;
import java.util.*;
@Component
@ConditionalOnProperty(name="game.messaging-enabled",havingValue="true",matchIfMissing=true)
public class EventConsumer {
    public static final String QUEUE="gamification-service.events",DELIVERY="gamification-service.delivery",FAILED="gamification-service.failed";
    private static final Logger LOG=LoggerFactory.getLogger(EventConsumer.class);
    private final Broker broker;private final EventCodec codec;private final Gamification game;
    private Connection connection;private Channel channel;
    public EventConsumer(Broker broker,EventCodec codec,Gamification game){this.broker=broker;this.codec=codec;this.game=game;}
    private void connect()throws Exception{
        if(channel!=null&&channel.isOpen())return;close();connection=broker.open();channel=connection.createChannel();channel.basicQos(1);
        channel.exchangeDeclare(broker.exchange,"topic",true);channel.exchangeDeclare(DELIVERY,"direct",true);channel.exchangeDeclare(FAILED,"direct",true);
        channel.queueDeclare(QUEUE,true,false,false,null);channel.queueBind(QUEUE,DELIVERY,"work");
        for(String key:List.of("user.registered","training.completed","progress.missed","progress.compliance"))channel.queueBind(QUEUE,broker.exchange,key);
        channel.queueDeclare(FAILED,true,false,false,null);channel.queueBind(FAILED,FAILED,"failed");
        int[] delay={1000,5000,15000};
        for(int i=0;i<delay.length;i++){
            String queue=QUEUE+".retry."+(i+1);channel.queueDeclare(queue,true,false,false,Map.of("x-message-ttl",delay[i],"x-dead-letter-exchange",DELIVERY,"x-dead-letter-routing-key","work"));channel.queueBind(queue,DELIVERY,"retry."+(i+1));
        }
    }
    @Scheduled(fixedDelayString="${game.consumer-delay-ms:1000}") public synchronized void scheduled(){
        try{connect();for(int i=0;i<20;i++){var delivery=channel.basicGet(QUEUE,false);if(delivery==null)break;process(delivery);}}
        catch(Exception e){LOG.warn("Consumer cycle deferred: {}",e.getClass().getSimpleName());close();}
    }
    private void process(GetResponse delivery)throws Exception{
        var props=delivery.getProps();var body=delivery.getBody();String eventId="unparsed";
        try{
            var event=codec.decode(body);eventId=event.eventId();
            if(!event.eventType().equals(delivery.getEnvelope().getRoutingKey())&&!delivery.getEnvelope().getExchange().equals(DELIVERY))throw new GameFailure(400,"Clave de enrutamiento incompatible");
            game.consume(event);channel.basicAck(delivery.getEnvelope().getDeliveryTag(),false);
        }catch(RuntimeException error){
            Map<String,Object> headers=new HashMap<>();if(props.getHeaders()!=null)headers.putAll(props.getHeaders());
            Object count=headers.get("game-retry-count");int retries=count instanceof Number n?(int)Math.max(0,Math.min(3,n.longValue())):0;
            boolean permanent=error instanceof GameFailure f&&f.status()<500;
            String destination=permanent||retries>=3?FAILED:DELIVERY;String routing=destination.equals(FAILED)?"failed":"retry."+(retries+1);
            headers.put("game-retry-count",retries+1);headers.put("game-failure",error instanceof GameFailure?error.getMessage():error.getClass().getSimpleName());
            // Confirm the durable retry/failure delivery BEFORE acknowledging the original.
            broker.confirmed(channel,destination,routing,new AMQP.BasicProperties.Builder().deliveryMode(2).contentType("application/json").contentEncoding("UTF-8").messageId(props.getMessageId()).type(props.getType()).headers(headers).build(),body);
            channel.basicAck(delivery.getEnvelope().getDeliveryTag(),false);LOG.warn("Event {} routed to {}: {}",eventId,routing,error.getClass().getSimpleName());
        }
    }
    @PreDestroy public synchronized void close(){try{if(channel!=null)channel.close();}catch(Exception ignored){}try{if(connection!=null)connection.close();}catch(Exception ignored){}channel=null;connection=null;}
}
