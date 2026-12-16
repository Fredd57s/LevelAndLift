package com.level_and_lift.game;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.level_and_lift.game.ports.outbound.*;
import com.level_and_lift.game.adapters.persistence.JdbcStore;
import com.level_and_lift.game.adapters.http.RemoteServices;
import com.level_and_lift.game.adapters.messaging.EventCodec;
import org.springframework.boot.*;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.ObjectMapper;
import java.time.Clock;
@SpringBootApplication @EnableScheduling
public class GameApplication {
    public static void main(String[] args){var ctx=SpringApplication.run(GameApplication.class,args);if(ctx.getEnvironment().getProperty("game.migrate-enabled",Boolean.class,false)||ctx.getEnvironment().getProperty("game.import-enabled",Boolean.class,false))SpringApplication.exit(ctx);}
    @Bean Clock clock(){return Clock.system(Model.ZONE);}
    @Bean Store store(JdbcTemplate jdbc,ObjectMapper json){return new JdbcStore(jdbc,json);}
    @Bean Transactions transactions(PlatformTransactionManager manager){var template=new TransactionTemplate(manager);return new Transactions(){public <T>T required(java.util.function.Supplier<T> work){return template.execute(status->work.get());}};}
    @Bean RemoteServices remoteServices(@Value("${game.auth-url}")String auth,@Value("${game.training-url}")String training,@Value("${game.progress-url}")String progress,@Value("${game.internal-token:}")String secret,ObjectMapper json,EventCodec codec){return new RemoteServices(auth,training,progress,secret,json,codec);}
    @Bean Gamification game(Store store,Transactions tx,ProgressStatus progress,Clock clock){return new GameService(store,tx,progress,clock);}
    @Bean ReservationReconciler reconciler(Store store,Gamification game,TrainingStatus training,Clock clock){return new ReservationReconciler(store,game,training,clock);}
}
