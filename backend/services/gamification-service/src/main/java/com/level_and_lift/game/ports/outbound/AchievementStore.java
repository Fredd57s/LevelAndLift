package com.level_and_lift.game.ports.outbound;
import com.level_and_lift.game.core.Achievements.*;
import java.time.Instant;
import java.util.*;
public interface AchievementStore {
    Map<Kind,Earned> earned(String user);
    void unlock(Earned achievement);
    Optional<Pause> pause(String user,String pauseId);
    void savePause(Pause pause);
    List<Pause> pauses(String user);
    Optional<Mission> missionAfter(String user,Instant boundary);
    int missionCount(String user,boolean recordsOnly);
}
