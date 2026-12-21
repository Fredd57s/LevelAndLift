package com.level_and_lift.training.adapters.api;
import com.level_and_lift.athleteprofile.adapters.ProfileIdentity;
import org.springframework.stereotype.Component;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import jakarta.servlet.http.HttpServletRequest;
@Component
public final class ProfileIdentityAdapter implements ProfileIdentity {
    @Override public String owner(HttpServletRequest request) {
        if (request.getAttribute("userId") instanceof String owner && !owner.isBlank()) return owner;
        throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Sesión requerida");
    }
}
