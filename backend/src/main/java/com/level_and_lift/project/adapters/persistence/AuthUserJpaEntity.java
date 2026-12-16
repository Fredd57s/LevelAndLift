package com.level_and_lift.project.adapters.persistence;

import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "app_users")
public class AuthUserJpaEntity {
    @Id
    private String id;
    @jakarta.persistence.Column(unique=true, nullable=false)
    private String username;
    @jakarta.persistence.Column(length=512, nullable=false)
    private String password;
    public void setPassword(String password) { this.password=password; }

    public AuthUserJpaEntity() {}

    public AuthUserJpaEntity(String id, String username, String password) {
        this.id = id;
        this.username = username;
        this.password = password;
    }

    public String getId() { return id; }
    public String getUsername() { return username; }
    public String getPassword() { return password; }
}