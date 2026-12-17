package com.level_and_lift.game.ports.outbound;
import java.util.function.Supplier;
public interface Transactions { <T>T required(Supplier<T> work); }
