package com.level_and_lift.project.core.application;
import com.level_and_lift.project.core.routine_planner.*;
import com.level_and_lift.project.core.rpg_engine.*;
import com.level_and_lift.project.ports.outbound.*;
import java.util.*;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
class CompleteRoutineServiceTest {
    @Test void emptyRoutineMustNotRewardOrPersist() {
        PlayerRepositoryPort players = mock(PlayerRepositoryPort.class);
        RoutineQuestRepositoryPort quests = mock(RoutineQuestRepositoryPort.class);
        PlayerStats stats = new PlayerStats(1, 0, 100);
        when(players.findByUserId("u")).thenReturn(Optional.of(stats));
        when(quests.findById("q")).thenReturn(Optional.of(new RoutineQuest("q", "Legs", List.of(), 1000)));
        var service = new CompleteRoutineService(players, quests, mock(AiRecommendationPort.class), new RpgDomainService(), new RoutinePlannerService());
        assertThrows(IllegalStateException.class, () -> service.execute("u", "q", false));
        assertEquals(0, stats.getXp());
        verify(players, never()).save(anyString(), any());
        verify(quests, never()).save(any());
    }
}
