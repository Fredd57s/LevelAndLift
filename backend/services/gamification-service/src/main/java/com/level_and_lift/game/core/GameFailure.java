package com.level_and_lift.game.core;
public class GameFailure extends RuntimeException {
    private final int status;
    public GameFailure(int status,String message) { super(message);this.status=status; }
    public int status(){return status;}
    public static GameFailure conflict(String message){return new GameFailure(409,message);}
    public static GameFailure unavailable(String message){return new GameFailure(503,message);}
}
