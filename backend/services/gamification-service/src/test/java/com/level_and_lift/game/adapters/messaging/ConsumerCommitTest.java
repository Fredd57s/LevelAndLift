package com.level_and_lift.game.adapters.messaging;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.Event;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.rabbitmq.client.*;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import java.time.Instant;
import java.util.Map;
import java.io.IOException;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
class ConsumerCommitTest {
    final String id="a5ec3e26-10ab-40cd-a304-197632661742",user="550e8400-e29b-41d4-a716-446655440000";
    @Test void acknowledgementFollowsCommittedUseCase()throws Exception{
        var game=mock(Gamification.class);var channel=mock(Channel.class);var codec=mock(EventCodec.class);
        var broker=new Broker("localhost",5672,"test","test","levelandlift","levelandlift.events");
        var consumer=new EventConsumer(broker,codec,game);ReflectionTestUtils.setField(consumer,"channel",channel);
        var event=new Event(id,"user.registered",Instant.now(),user,"fingerprint",null,null,0,null);
        when(codec.decode(any())).thenReturn(event);
        consumer.process(new GetResponse(new Envelope(1,false,broker.exchange,"user.registered"),new AMQP.BasicProperties.Builder().messageId(id).type("user.registered").build(),new byte[0],0));
        var order=inOrder(game,channel);order.verify(game).consume(event);order.verify(channel).basicAck(1,false);
    }
    @Test void lostAckPropagatesAsTransportFailureInsteadOfRepublishingCommittedWork()throws Exception{
        var game=mock(Gamification.class);var channel=mock(Channel.class);var codec=mock(EventCodec.class);
        var broker=spy(new Broker("localhost",5672,"test","test","levelandlift","levelandlift.events"));
        var consumer=new EventConsumer(broker,codec,game);ReflectionTestUtils.setField(consumer,"channel",channel);
        when(codec.decode(any())).thenReturn(new Event(id,"user.registered",Instant.now(),user,"fingerprint",null,null,0,null));
        doThrow(new IOException("transport lost")).when(channel).basicAck(1,false);
        assertThrows(IOException.class,()->consumer.process(new GetResponse(new Envelope(1,false,broker.exchange,"user.registered"),new AMQP.BasicProperties.Builder().messageId(id).build(),new byte[0],0)));
        verify(game).consume(any());verify(broker,never()).confirmed(any(),anyString(),anyString(),any(),any());
    }
}
