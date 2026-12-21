package com.level_and_lift.auth.core;
public class AuthFailure extends RuntimeException {
    public enum Kind { INVALID_INPUT, DUPLICATE_NAME, BAD_CREDENTIALS, INVALID_SESSION }
    private final Kind kind;
    public AuthFailure(Kind kind) { super(kind.name()); this.kind = kind; }
    public Kind kind() { return kind; }
}
