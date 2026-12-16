package com.level_and_lift.auth;
import org.springframework.boot.*;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.scheduling.annotation.EnableScheduling;
import com.level_and_lift.auth.ports.inbound.Authentication;
import com.level_and_lift.auth.ports.outbound.*;
import com.level_and_lift.auth.core.AuthenticationService;
import com.level_and_lift.auth.adapters.persistence.*;
import com.level_and_lift.auth.adapters.security.*;
import java.time.Clock;
@SpringBootApplication @EnableScheduling
public class AuthApplication {
    public static void main(String[] args) {
        var context=SpringApplication.run(AuthApplication.class,args);
        if(context.getEnvironment().getProperty("auth.import.enabled",Boolean.class,false) || context.getEnvironment().getProperty("auth.migrate.enabled",Boolean.class,false)) SpringApplication.exit(context);
    }
    @Bean Clock clock() { return Clock.systemUTC(); }
    @Bean Accounts accounts(JdbcTemplate jdbc) { return new JdbcAccounts(jdbc); }
    @Bean Sessions sessions(JdbcTemplate jdbc) { return new JdbcSessions(jdbc); }
    @Bean Passwords passwords() { return new Pbkdf2Passwords(); }
    @Bean Tokens tokens() { return new OpaqueTokens(); }
    @Bean RegistrationEvents registrationEvents(JdbcTemplate jdbc) { return new JdbcRegistrationEvents(jdbc); }
    @Bean Transactions transactions(PlatformTransactionManager manager) { return new SpringTransactions(manager); }
    @Bean Authentication authentication(Accounts a,Sessions s,Passwords p,Tokens t,RegistrationEvents e,Transactions tx,Clock c) { return new AuthenticationService(a,s,p,t,e,tx,c); }
}
