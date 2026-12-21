package com.level_and_lift.auth.ports.outbound;
import com.level_and_lift.auth.core.UserRegistered;
public interface RegistrationEvents { void append(UserRegistered event); }
