package com.level_and_lift.project.core.application;
import com.level_and_lift.project.core.routine_planner.*;
import com.level_and_lift.project.core.rpg_engine.*;
import com.level_and_lift.project.core.progression.PersonalRecordDetector;
import com.level_and_lift.project.ports.inbound.CompleteRoutineUseCase;
import com.level_and_lift.project.ports.outbound.*;
import java.time.*;
public class CompleteRoutineService implements CompleteRoutineUseCase {

    private final PlayerRepositoryPort players;
    private final RoutineQuestRepositoryPort quests;
    private final RpgDomainService rpg;
    private final RoutinePlannerService planner;
    private final Clock clock;

    public CompleteRoutineService(PlayerRepositoryPort players,RoutineQuestRepositoryPort quests,AiRecommendationPort ai,RpgDomainService rpg,RoutinePlannerService planner){this(players,quests,ai,rpg,planner,Clock.systemUTC());}

    public CompleteRoutineService(PlayerRepositoryPort players,RoutineQuestRepositoryPort quests,AiRecommendationPort ai,RpgDomainService rpg,RoutinePlannerService planner,Clock clock){this.players=players;this.quests=quests;this.rpg=rpg;this.planner=planner;this.clock=clock;}

    public void execute(String userId,String questId,boolean ignoredClientRecord){
        var player=players.findByUserId(userId).orElseThrow(() -> new IllegalArgumentException("Jugador no encontrado"));

        new ReviewInactivityService(quests,clock).review(userId,player);

        var quest=quests.findById(questId).orElseThrow(() -> new IllegalArgumentException("Mision no encontrada"));

        if(quest.getScheduledDate()!=null && quest.getScheduledDate().isAfter(LocalDate.now(clock)))throw new IllegalStateException("La mision esta programada para otra fecha");

        if(quest.getStatus()==RoutineStatus.COMPLETED)throw new IllegalStateException("La mision ya fue completada");
        if(quest.isExcused())throw new IllegalStateException("La sesión está pausada o cancelada");
        if(planner.evaluateQuestCompletion(quest)!=RoutineStatus.COMPLETED)throw new IllegalStateException("Registra al menos el 80% de los ejercicios");
        var history=quests.findByOwnerId(userId).stream().filter(q -> userId.equals(q.getOwnerId()) && q.getStatus()==RoutineStatus.COMPLETED && !q.getQuestId().equals(questId)).toList();
        boolean record=new PersonalRecordDetector().isRecord(quest,history);
        var rank=rpg.processMissionCompletion(player,quest.getBaseXpReward(),record,player.getRank(),player.getTotalPersonalRecords());
        player.updateProgression(rank,record,LocalDate.now(clock));
        quest.setCompletedAt(clock.instant());
        quests.save(quest);
        player.applyCompliance(new com.level_and_lift.project.core.progression.ComplianceStreak().calculate(quests.findByOwnerId(userId),clock));
        players.save(userId,player);
    }
}
