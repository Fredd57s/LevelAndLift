package com.level_and_lift.game.core;
import java.time.*;
import java.util.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
public final class Model {
    private Model() {}
    public static final ZoneId ZONE=ZoneId.of("America/Guayaquil");
    public enum Rank { NOVICE, ATHLETE, GLADIATOR }
    public record Compliance(int currentDays,int bestDays,int currentWeeks,int bestWeeks,int completedDaysThisWeek,
                             int plannedDaysThisWeek,int pausedSessionsThisWeek,int rescheduledSessionsThisWeek) {
        public static Compliance empty(){return new Compliance(0,0,0,0,0,0,0,0);}
        public Compliance {
            if(currentDays<0||bestDays<currentDays||currentWeeks<0||bestWeeks<currentWeeks||completedDaysThisWeek<0||plannedDaysThisWeek<completedDaysThisWeek||pausedSessionsThisWeek<0||rescheduledSessionsThisWeek<0)
                throw new GameFailure(400,"Cumplimiento inválido");
        }
    }
    public record Player(String userId,int level,int xp,int hp,Rank rank,int totalPersonalRecords,int streakDays,
                         LocalDate lastWorkoutDate,LocalDate lastRecoveryDate,long complianceRevision,Compliance compliance) {
        public Player {
            if(level<1||level>1000000||xp<0||hp<0||hp>100||rank==null||totalPersonalRecords<0||streakDays<0||complianceRevision<0||compliance==null)
                throw new GameFailure(400,"Perfil RPG inválido");
        }
        public static Player initial(String user){return new Player(user,1,0,100,Rank.NOVICE,0,0,null,null,0,Compliance.empty());}
        public Player recover(LocalDate today){
            if(today.equals(lastRecoveryDate))throw GameFailure.conflict("Ya registraste recuperación hoy");
            if(hp==100)throw GameFailure.conflict("Tu HP ya está completo");
            return new Player(userId,level,xp,Math.min(100,hp+25),rank,totalPersonalRecords,streakDays,lastWorkoutDate,today,complianceRevision,compliance);
        }
        public Player penalize(){return new Player(userId,level,xp,Math.max(0,hp-15),rank,totalPersonalRecords,streakDays,lastWorkoutDate,lastRecoveryDate,complianceRevision,compliance);}
        // HP is authorized at reservation time. A later penalty must not invalidate an already confirmed workout.
        public Player reward(int base,boolean record,LocalDate completedOn){
            long value=(long)xp+base+(record?base/2:0);int nextLevel=level,nextHp=hp;
            while(value>=nextLevel*1000L){value-=nextLevel*1000L;nextLevel++;nextHp=100;}
            int records=Math.addExact(totalPersonalRecords,record?1:0);Rank nextRank=rank;
            if(rank==Rank.NOVICE&&nextLevel>=5&&records>=3)nextRank=Rank.ATHLETE;
            else if(rank==Rank.ATHLETE&&nextLevel>=15&&records>=10)nextRank=Rank.GLADIATOR;
            LocalDate date=lastWorkoutDate==null||completedOn.isAfter(lastWorkoutDate)?completedOn:lastWorkoutDate;
            // Compliance/streak is owned by T15; completion cannot overwrite a newer projection.
            return new Player(userId,nextLevel,Math.toIntExact(value),nextHp,nextRank,records,streakDays,date,lastRecoveryDate,complianceRevision,compliance);
        }
        public Player project(long revision,Compliance summary){return new Player(userId,level,xp,hp,rank,totalPersonalRecords,summary.currentDays(),lastWorkoutDate,lastRecoveryDate,revision,summary);}
    }
    public record Exercise(String name,int sets,int reps,double weightKg,boolean eligibleForRecord) {
        public Exercise {
            if(name==null||name.isBlank()||name.trim().length()>200||sets<0||sets>100||reps<0||reps>1000||!Double.isFinite(weightKg)||weightKg<0||weightKg>2000)
                throw new GameFailure(400,"Resultado de ejercicio inválido");
        }
        public String key(){return name.trim().toLowerCase(Locale.ROOT);}
        public double volume(){return sets*(double)reps*weightKg;}
    }
    public record Completion(String questId,long revision,LocalDate scheduledDate,Instant completedAt,int baseXp,double completionRate,List<Exercise> exercises) {
        public Completion {
            uuid(questId);
            if(revision<1||scheduledDate==null||completedAt==null||baseXp<0||baseXp>1000000||!Double.isFinite(completionRate)||completionRate<.8||completionRate>1||exercises==null||exercises.isEmpty()||exercises.size()>50)
                throw new GameFailure(400,"Cierre de misión inválido");
            if(scheduledDate.isAfter(completedAt.atZone(ZONE).toLocalDate()))throw new GameFailure(400,"Misión futura");
            exercises=List.copyOf(exercises);
        }
        public String fingerprint(){return digest(questId+"|"+scheduledDate+"|"+completedAt+"|"+baseXp+"|"+completionRate+"|"+exercises);}
    }
    public record Event(String eventId,String eventType,Instant occurredAt,String userId,String fingerprint,Completion completion,LocalDate missedDate,long revision,Compliance compliance,Achievements.PauseChange pause) {
        public Event(String eventId,String eventType,Instant occurredAt,String userId,String fingerprint,Completion completion,LocalDate missedDate,long revision,Compliance compliance) { this(eventId,eventType,occurredAt,userId,fingerprint,completion,missedDate,revision,compliance,null); }
    }
    public record Reservation(String questId,String userId,String reservationId,String status,Instant authorizedAt,Instant updatedAt) {}
    public record Reward(String questId,String userId,String fingerprint) {}
    public record RewardSummary(long pendingCount) {}
    public record Outgoing(String eventId,String eventType,Instant occurredAt,Map<String,Object> data) {}
    public record Projection(long revision,Compliance compliance) {}
    public record Settlement(String userId,String questId,String status,boolean closureFinal,Event completion) {}
    public static void uuid(String id){try{if(!UUID.fromString(id).toString().equalsIgnoreCase(id))throw new IllegalArgumentException();}catch(RuntimeException e){throw new GameFailure(400,"Identificador UUID inválido");}}
    public static String stableId(String key){return UUID.nameUUIDFromBytes(key.getBytes(StandardCharsets.UTF_8)).toString();}
    public static String digest(String text){try{return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8)));}catch(NoSuchAlgorithmException e){throw new IllegalStateException(e);}}
}
