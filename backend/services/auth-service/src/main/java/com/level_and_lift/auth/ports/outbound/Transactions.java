package com.level_and_lift.auth.ports.outbound;
import java.util.function.Supplier;
public interface Transactions { <T> T required(Supplier<T> action); }
