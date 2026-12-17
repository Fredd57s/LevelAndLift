package com.level_and_lift.game.adapters.messaging;
import com.rabbitmq.client.*;
import org.springframework.stereotype.Component;
import org.springframework.beans.factory.annotation.Value;
import java.util.concurrent.atomic.AtomicBoolean;
@Component
public class Broker {
    public final String exchange;
    private final ConnectionFactory factory=new ConnectionFactory();
    public Broker(@Value("${game.broker.host}")String host,@Value("${game.broker.port}")int port,@Value("${game.broker.user}")String user,@Value("${game.broker.password}")String password,@Value("${game.broker.vhost}")String vhost,@Value("${game.broker.exchange}")String exchange){
        this.exchange=exchange;factory.setHost(host);factory.setPort(port);factory.setUsername(user);factory.setPassword(password);factory.setVirtualHost(vhost);factory.setConnectionTimeout(2000);factory.setHandshakeTimeout(2000);factory.setAutomaticRecoveryEnabled(false);
    }
    public Connection open()throws Exception{return factory.newConnection();}
    public void confirmed(Channel channel,String exchange,String routing,AMQP.BasicProperties properties,byte[] body)throws Exception{
        var returned=new AtomicBoolean();ReturnListener listener=(code,text,ex,key,props,bytes)->returned.set(true);channel.addReturnListener(listener);
        try{channel.confirmSelect();channel.basicPublish(exchange,routing,true,properties,body);channel.waitForConfirmsOrDie(5000);if(returned.get())throw new IllegalStateException("Message has no durable route");}
        finally{channel.removeReturnListener(listener);}
    }
}
