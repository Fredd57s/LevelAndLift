package com.level_and_lift.athleteprofile;

import com.level_and_lift.athleteprofile.adapters.*;
import com.level_and_lift.athleteprofile.application.ProfileService;
import com.level_and_lift.athleteprofile.ports.ProfileStore;
import org.springframework.context.annotation.*;
import org.springframework.beans.factory.InitializingBean;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.flywaydb.core.Flyway;
import javax.sql.DataSource;

@Configuration(proxyBeanMethods=false)
@Import(ProfileController.class)
public class ProfileModule {
    @Bean InitializingBean profileSchema(DataSource source, @Value("${profile.migrate-on-start:${spring.flyway.enabled:true}}") boolean migrate) {
        return () -> { if (migrate) Flyway.configure().dataSource(source).locations("classpath:db/profile").table("profile_schema_history").baselineOnMigrate(true).baselineVersion("0").cleanDisabled(true).load().migrate(); };
    }
    @Bean @DependsOn("profileSchema") ProfileStore profileStore(JdbcTemplate jdbc, PlatformTransactionManager transactions) { return new JdbcProfileStore(jdbc, new TransactionTemplate(transactions)); }
    @Bean ProfileService profileService(ProfileStore store) { return new ProfileService(store); }
}
