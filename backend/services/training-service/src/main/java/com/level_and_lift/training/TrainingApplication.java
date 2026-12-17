package com.level_and_lift.training;

import java.time.*;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.beans.factory.annotation.Value;

@org.springframework.context.annotation.Import(com.level_and_lift.athleteprofile.ProfileModule.class)
@SpringBootApplication
public class TrainingApplication {
    public static void main(String[] args) {
        var app = SpringApplication.run(TrainingApplication.class, args);
        if (app.getEnvironment().getProperty("profile.exit-after-migrate", Boolean.class, false)) app.close();
    }

    @Bean
    Clock clock(@Value("${APP_TIME_ZONE:America/Guayaquil}") String zone) {
        return Clock.system(ZoneId.of(zone));
    }
}
