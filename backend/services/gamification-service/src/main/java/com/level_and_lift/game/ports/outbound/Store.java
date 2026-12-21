package com.level_and_lift.game.ports.outbound;
import com.level_and_lift.game.core.Model.*;
import java.time.*;
import java.util.*;
public interface Store {
    Optional<Player> player(String user,boolean lock);
    void initialize(String user);
    void save(Player player);
    Optional<Reservation> reservation(String quest);
    void saveReservation(Reservation reservation);
    Optional<Reward> reward(String quest);
    long pendingRewards(String user);
    void reward(String user,Completion completion,int awarded,boolean record);
    boolean missed(String user,LocalDate day);
    void markMissed(String user,LocalDate day,boolean penalized);
    Map<String,Double> records(String user);
    void record(String user,String exercise,double volume);
    Optional<String> processed(String eventId);
    void processed(Event event,Instant now);
    void emit(Outgoing event);
    List<Reservation> pendingBefore(Instant instant,int limit);
}
