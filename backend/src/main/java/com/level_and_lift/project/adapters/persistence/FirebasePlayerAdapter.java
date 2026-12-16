package com.level_and_lift.project.adapters.persistence;

import com.google.api.core.ApiFuture;
import com.google.cloud.firestore.DocumentReference;
import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import com.level_and_lift.project.core.rpg_engine.PlayerStats;
import com.level_and_lift.project.ports.outbound.PlayerRepositoryPort;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ExecutionException;

@Component
@org.springframework.boot.autoconfigure.condition.ConditionalOnProperty(name="app.firebase.enabled",havingValue="true")
public class FirebasePlayerAdapter implements PlayerRepositoryPort {

    private final Firestore firestore;
    private static final String COLLECTION_NAME = "players";

    public FirebasePlayerAdapter(Firestore firestore) {
        this.firestore = firestore;
    }

    @Override
    public Optional<PlayerStats> findByUserId(String userId) {
        try {
            DocumentReference docRef = firestore.collection(COLLECTION_NAME).document(userId);
            ApiFuture<DocumentSnapshot> future = docRef.get();
            DocumentSnapshot document = future.get();

            if (document.exists()) {
                PlayerStats stats = new PlayerStats(
                        document.getLong("level").intValue(),
                        document.getLong("xp").intValue(),
                        document.getLong("hp").intValue()
                );
                return Optional.of(stats);
            }
            return Optional.empty();
        } catch (InterruptedException | ExecutionException e) {
            throw new RuntimeException("Error al consultar Firebase para el usuario: " + userId, e);
        }
    }

    @Override
    public void save(String userId, PlayerStats stats) {
        Map<String, Object> playerData = new HashMap<>();
        playerData.put("level", stats.getLevel());
        playerData.put("xp", stats.getXp());
        playerData.put("hp", stats.getHp());

        firestore.collection(COLLECTION_NAME).document(userId).set(playerData);
    }
}