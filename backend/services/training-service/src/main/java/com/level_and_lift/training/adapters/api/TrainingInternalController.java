package com.level_and_lift.training.adapters.api;

import com.level_and_lift.training.adapters.persistence.TrainingReadModel;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.List;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/internal/training/quests")
public class TrainingInternalController {
    private final TrainingReadModel readModel;
    private final byte[] expectedToken;

    public TrainingInternalController(TrainingReadModel readModel,
                                      @Value("${TRAINING_INTERNAL_TOKEN:}") String token) {
        this.readModel = readModel;
        this.expectedToken = token.getBytes(StandardCharsets.UTF_8);
    }

    @GetMapping("/{id}/projection")
    Object project(@PathVariable UUID id, @RequestHeader(value = "X-Service-Token", required = false) List<String> tokens) {
        requireService(tokens);
        return readModel.projection(id.toString());
    }

    @GetMapping("/{id}/settlement")
    Object settlement(@PathVariable UUID id, @RequestHeader(value = "X-Service-Token", required = false) List<String> tokens) {
        requireService(tokens);
        return readModel.settlement(id.toString());
    }

    private void requireService(List<String> tokens) {
        if (expectedToken.length == 0 || tokens == null || tokens.size() != 1 ||
            !MessageDigest.isEqual(expectedToken, tokens.getFirst().getBytes(StandardCharsets.UTF_8))) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        }
    }
}
