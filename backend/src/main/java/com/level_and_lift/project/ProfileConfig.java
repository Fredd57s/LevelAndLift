package com.level_and_lift.project;
import com.level_and_lift.athleteprofile.ProfileModule;
import com.level_and_lift.athleteprofile.adapters.ProfileIdentity;
import org.springframework.context.annotation.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
@Configuration(proxyBeanMethods=false)
@Import(ProfileModule.class)
public class ProfileConfig {
    @Bean ProfileIdentity legacyProfileIdentity() {
        return request -> {
            Object owner = request.getAttribute("userId");
            if (!(owner instanceof String value) || value.isBlank()) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Sesión requerida");
            return value;
        };
    }
}
