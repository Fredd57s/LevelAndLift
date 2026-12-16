package com.level_and_lift.training;

import java.time.*;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.beans.factory.annotation.Value;

@SpringBootApplication
public class TrainingApplication {
    public static void main(String[] args) {
        SpringApplication.run(TrainingApplication.class, args);
    }

    @Bean
    Clock clock(@Value("${APP_TIME_ZONE:America/Guayaquil}") String zone) {
        return Clock.system(ZoneId.of(zone));
    }
}
