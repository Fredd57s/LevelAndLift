package com.level_and_lift.game;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.level_and_lift.game.adapters.messaging.EventCodec;
import org.springframework.boot.SpringApplication;
import java.nio.file.*;
import java.util.Arrays;
/** Test-only process: commit the real use case while the harness holds its AMQP delivery unacknowledged. */
public class CommitProbe {
    public static void main(String[] args)throws Exception{
        String db=System.getenv("EVENTS17_GAME_DB_URL");
        if(db==null||!db.matches(".*?/game(16|17)_test(?:[?].*)?"))throw new IllegalStateException("Isolated event-test database required");
        var context=new SpringApplication(GameApplication.class).run(Arrays.copyOfRange(args,1,args.length));
        try{context.getBean(Gamification.class).consume(context.getBean(EventCodec.class).decode(Files.readAllBytes(Path.of(args[0]))));}
        finally{context.close();}
        System.out.println("Committed business mutation without an AMQP acknowledgement");
    }
}
