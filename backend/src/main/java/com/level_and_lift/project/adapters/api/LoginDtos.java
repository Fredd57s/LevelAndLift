package com.level_and_lift.project.adapters.api;

public class LoginDtos {

    public static class LoginRequest {
        public String username;
        public String password;
    }

    public static class LoginResponse {
        public String id;
        public String username;

        public LoginResponse(String id, String username) {
            this.id = id;
            this.username = username;
        }
    }
}