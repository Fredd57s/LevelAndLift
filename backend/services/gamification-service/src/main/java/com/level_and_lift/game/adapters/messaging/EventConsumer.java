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
    public static final String QUEUE=EventTopology.field("queue"),DELIVERY=EventTopology.field("deliveryExchange"),FAILED=EventTopology.field("failedQueue");
    private static final Logger LOG=LoggerFactory.getLogger(EventConsumer.class);
    private final Broker broker;private final EventCodec codec;private final Gamification game;
    private Connection connection;private Channel channel;
    public EventConsumer(Broker broker,EventCodec codec,Gamification game){this.broker=broker;this.codec=codec;this.game=game;}
    private void connect()throws Exception{
        if(channel!=null&&channel.isOpen())return;close();connection=broker.open();channel=connection.createChannel();channel.basicQos(1);
        channel.exchangeDeclare(broker.exchange,"topic",true);channel.exchangeDeclare(DELIVERY,"direct",true);channel.exchangeDeclare(FAILED,"direct",true);
        channel.queueDeclare(QUEUE,true,false,false,null);channel.queueBind(QUEUE,DELIVERY,"work");
        for(String key:EventTopology.bindings())channel.queueBind(QUEUE,broker.exchange,key);
        channel.queueDeclare(FAILED,true,false,false,null);channel.queueBind(FAILED,FAILED,"failed");
        int[] delay=EventTopology.delays();
        for(int i=0;i<delay.length;i++){
            String queue=QUEUE+".retry."+(i+1);channel.queueDeclare(queue,true,false,false,Map.of("x-message-ttl",delay[i],"x-dead-letter-exchange",DELIVERY,"x-dead-letter-routing-key","work"));channel.queueBind(queue,DELIVERY,"retry."+(i+1));
        }
    }
    @Scheduled(fixedDelayString="${game.consumer-delay-ms:1000}") public synchronized void scheduled(){
        try{connect();for(int i=0;i<20;i++){var delivery=channel.basicGet(QUEUE,false);if(delivery==null)break;process(delivery);}}
        catch(Exception e){LOG.warn("Consumer cycle deferred: {}",e.getClass().getSimpleName());close();}
    }
    void process(GetResponse delivery)throws Exception{
        var props=delivery.getProps();var body=delivery.getBody();String eventId="unparsed",eventType="unparsed";
        try{Model.uuid(props.getMessageId());eventId=props.getMessageId();}catch(RuntimeException ignored){}
        Map<String,Object> headers=new HashMap<>();if(props.getHeaders()!=null)headers.putAll(props.getHeaders());
        boolean publicDelivery=broker.exchange.equals(delivery.getEnvelope().getExchange());
        String originalExchange=publicDelivery?delivery.getEnvelope().getExchange():String.valueOf(headers.getOrDefault("x-event-original-exchange",broker.exchange));
        String originalKey=publicDelivery?delivery.getEnvelope().getRoutingKey():headers.containsKey("x-event-original-routing-key")?headers.get("x-event-original-routing-key").toString():props.getType();
        try{
            var event=codec.decode(body);eventId=event.eventId();eventType=event.eventType();
            if(!publicDelivery&&!DELIVERY.equals(delivery.getEnvelope().getExchange()))throw new GameFailure(400,"Exchange incompatible");
            if((publicDelivery&&!eventType.equals(delivery.getEnvelope().getRoutingKey()))||(!publicDelivery&&originalKey!=null&&!eventType.equals(originalKey)))throw new GameFailure(400,"Clave de enrutamiento incompatible");
            if(props.getMessageId()!=null&&!props.getMessageId().equals(eventId))throw new GameFailure(400,"messageId no coincide con eventId");
            if(props.getType()!=null&&!props.getType().equals(eventType))throw new GameFailure(400,"Tipo AMQP incompatible");
            if(props.getContentType()!=null&&!props.getContentType().split(";")[0].trim().equalsIgnoreCase("application/json"))throw new GameFailure(400,"Contenido AMQP incompatible");
            if(props.getContentEncoding()!=null&&!props.getContentEncoding().replace("-","").equalsIgnoreCase("utf8"))throw new GameFailure(400,"Codificación AMQP incompatible");
            game.consume(event);
        }catch(RuntimeException error){
            int retries=EventTopology.retryCount(headers,publicDelivery);
            boolean permanent=error instanceof GameFailure f&&f.status()<500,exhausted=retries>=EventTopology.MAX_RETRIES;
            String category=permanent?"permanent":exhausted?"exhausted":"retry";
            String destination=permanent||exhausted?FAILED:DELIVERY,routing=permanent||exhausted?"failed":"retry."+(retries+1);
            String reason=error instanceof GameFailure?error.getMessage():error.getClass().getSimpleName(),at=java.time.Instant.now().toString();
            headers.put("x-event-consumer","gamification-service");headers.put("x-event-id",eventId);headers.put("x-event-type",eventType);
            headers.put("x-event-retry-count",retries+1);headers.put("x-event-original-exchange",originalExchange);headers.put("x-event-original-routing-key",originalKey==null?eventType:originalKey);
            headers.put("x-event-failure-category",category);headers.put("x-event-failure-reason",reason);headers.put("x-event-last-failed-at",at);headers.putIfAbsent("x-event-first-failed-at",at);
            headers.put(EventTopology.field("retryHeader"),retries+1);headers.put(EventTopology.field("failureHeader"),reason);
            broker.confirmed(channel,destination,routing,new AMQP.BasicProperties.Builder().deliveryMode(2).contentType("application/json").contentEncoding("UTF-8").messageId(props.getMessageId()).type(props.getType()).headers(headers).build(),body);
            LOG.warn("Event {} consumer=gamification-service category={} retries={} reason={}",eventId,category,retries+1,error.getClass().getSimpleName());
        }
        // Ack failures are transport failures: close/reconnect and let inbox handle redelivery, not another application retry.
        channel.basicAck(delivery.getEnvelope().getDeliveryTag(),false);
    }
    @PreDestroy public synchronized void close(){try{if(channel!=null)channel.close();}catch(Exception ignored){}try{if(connection!=null)connection.close();}catch(Exception ignored){}channel=null;connection=null;}
}
