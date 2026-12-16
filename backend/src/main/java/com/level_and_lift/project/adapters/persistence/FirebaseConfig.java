package com.level_and_lift.project.adapters.persistence;

import com.google.auth.oauth2.GoogleCredentials;
import com.google.cloud.firestore.Firestore;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import com.google.firebase.cloud.FirestoreClient;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.io.IOException;
import java.io.InputStream;

@Configuration
@org.springframework.boot.autoconfigure.condition.ConditionalOnProperty(name="app.firebase.enabled",havingValue="true")
public class FirebaseConfig {

    @Bean
    public Firestore firestore(@org.springframework.beans.factory.annotation.Value("${app.firebase.credentials:}") String credentialsPath) throws IOException {
        // Busca el archivo JSON con las credenciales de tu Service Account dentro de src/main/resources
        InputStream serviceAccount = credentialsPath.isBlank() ? null : new java.io.FileInputStream(credentialsPath);

        if (serviceAccount == null) {
            throw new RuntimeException("Configura app.firebase.credentials con una ruta externa de credenciales.");
        }

        FirebaseOptions options = FirebaseOptions.builder()
                .setCredentials(GoogleCredentials.fromStream(serviceAccount))
                .build();

        // Evita inicializar la app múltiples veces si el contexto de Spring se recarga
        if (FirebaseApp.getApps().isEmpty()) {
            FirebaseApp.initializeApp(options);
        }

        return FirestoreClient.getFirestore();
    }
}