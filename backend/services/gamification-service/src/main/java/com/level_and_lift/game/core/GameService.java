package com.level_and_lift.game.core;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.level_and_lift.game.ports.outbound.*;
import java.time.*;
import java.util.*;
public class GameService implements Gamification {
    private final AchievementService achievements;private final Store store;private final Transactions tx;private final ProgressStatus progress;private final Clock clock;
    public GameService(Store store,Transactions tx,ProgressStatus progress,Clock clock,AchievementService achievements){this.achievements=achievements;this.store=store;this.tx=tx;this.progress=progress;this.clock=clock;}
    private Player player(String id,boolean lock){Model.uuid(id);return store.player(id,lock).orElseThrow(()->GameFailure.unavailable("Tu jugador se está inicializando; vuelve a consultar"));}
    public Achievements.Summary achievements(String user){return achievements.summary(player(user,false));}
    public Player stats(String user){return player(user,false);}
    public RewardSummary rewards(String user){player(user,false);return new RewardSummary(store.pendingRewards(user));}
    public Player recover(String user){return tx.required(()->{var next=player(user,true).recover(LocalDate.now(clock.withZone(Model.ZONE)));store.save(next);return next;});}
    public Reservation reserve(String user,String quest){
        Model.uuid(quest);
        return tx.required(()->{
            var p=player(user,true);var previous=store.reservation(quest);
            if(previous.isPresent()){
                var r=previous.get();if(!r.userId().equals(user))throw new GameFailure(404,"Misión no encontrada");
                if(!r.status().equals("RELEASED"))return r;
            }
            if(store.reward(quest).isPresent())throw GameFailure.conflict("Misión histórica ya liquidada");
            if(p.hp()==0)throw GameFailure.conflict("Estado crítico: 0 HP. Necesitas recuperación");
            var now=clock.instant();var r=new Reservation(quest,user,Model.stableId("reservation:"+quest),"AUTHORIZED",now,now);store.saveReservation(r);return r;
        });
    }
    public void release(String user,String quest){
        Model.uuid(quest);
        tx.required(()->{player(user,true);store.reservation(quest).ifPresent(r->{
            if(!r.userId().equals(user))throw new GameFailure(404,"Misión no encontrada");
            if(r.status().equals("SETTLED"))throw GameFailure.conflict("La recompensa ya está liquidada");
            store.saveReservation(new Reservation(quest,user,r.reservationId(),"RELEASED",r.authorizedAt(),clock.instant()));
        });return null;});
    }
    public void consume(Event e){
        Model.uuid(e.eventId());Model.uuid(e.userId());
        tx.required(()->{
            if(duplicate(e))return null;
            if(e.eventType().equals("user.registered"))store.initialize(e.userId());
            var p=player(e.userId(),true);
            if(duplicate(e))return null;
            switch(e.eventType()){
                case "user.registered" -> { /* Never reset an existing/imported player. */ }
                case "training.completed" -> complete(p,e.completion());
                case "training.paused","training.resumed" -> achievements.pause(e);
                case "progress.missed" -> {
                    if(e.missedDate()==null||!e.missedDate().isBefore(LocalDate.now(clock.withZone(Model.ZONE))))throw new GameFailure(400,"Incumplimiento debe corresponder a un día pasado");
                    if(!store.missed(p.userId(),e.missedDate())){store.save(p.penalize());store.markMissed(p.userId(),e.missedDate(),true);}
                }
                case "progress.compliance" -> {
                    if(e.revision()>p.complianceRevision()){
                        var projection=new Projection(e.revision(),e.compliance());
                        if(e.revision()!=p.complianceRevision()+1){
                            projection=progress.lookup(p.userId());
                            if(projection.revision()<e.revision())throw GameFailure.unavailable("Proyección de cumplimiento incompleta");
                        }
                        store.save(p.project(projection.revision(),projection.compliance()));
                        achievements.compliance(p.userId(),projection);
                    }
                }
                default -> throw new GameFailure(400,"Tipo de evento incompatible");
            }
            store.processed(e,clock.instant());return null;
        });
    }
    private boolean duplicate(Event e){var seen=store.processed(e.eventId());if(seen.isEmpty())return false;if(!seen.get().equals(e.fingerprint()))throw GameFailure.conflict("eventId reutilizado con otro contenido");return true;}
    private void complete(Player p,Completion c){
        if(c==null)throw new GameFailure(400,"Falta liquidación");
        var prior=store.reward(c.questId());
        if(prior.isPresent()){
            var r=prior.get();if(!r.userId().equals(p.userId())||(r.fingerprint()!=null&&!r.fingerprint().equals(c.fingerprint())))throw GameFailure.conflict("Misión reutilizada con otra liquidación");
            return;
        }
        var reservation=store.reservation(c.questId()).orElseThrow(()->GameFailure.unavailable("Falta autorización de HP para la misión"));
        if(!reservation.userId().equals(p.userId()))throw GameFailure.conflict("Autorización pertenece a otro jugador");
        if(!reservation.status().equals("AUTHORIZED"))throw GameFailure.unavailable("Autorización no activa; reconciliar con Entrenamientos");
        var baselines=store.records(p.userId());var improvements=new TreeMap<String,Double>();
        for(var x:c.exercises())if(x.eligibleForRecord()&&baselines.getOrDefault(x.key(),0d)>0&&x.volume()>baselines.get(x.key()))improvements.merge(x.key(),x.volume(),Math::max);
        boolean record=!improvements.isEmpty();var next=p.reward(c.baseXp(),record,c.completedAt().atZone(Model.ZONE).toLocalDate());
        store.save(next);store.reward(p.userId(),c,c.baseXp()+(record?c.baseXp()/2:0),record);
        // Historical incomplete exercise executions remain comparable, as in PersonalRecordDetector.
        var volumes=new TreeMap<String,Double>();for(var x:c.exercises())volumes.merge(x.key(),x.volume(),Math::max);
        volumes.forEach((name,volume)->store.record(p.userId(),name,Math.max(volume,baselines.getOrDefault(name,0d))));
        store.saveReservation(new Reservation(c.questId(),p.userId(),reservation.reservationId(),"SETTLED",reservation.authorizedAt(),clock.instant()));
        for(int level=p.level()+1;level<=next.level();level++)store.emit(new Outgoing(Model.stableId("player.level-up:"+p.userId()+":"+level),"player.level-up",clock.instant(),Map.of("userId",p.userId(),"questId",c.questId(),"level",level)));
        achievements.completed(p.userId(),c,record);
        improvements.forEach((exercise,volume)->store.emit(new Outgoing(Model.stableId("player.record:"+c.questId()+":"+exercise),"player.record",clock.instant(),Map.of("userId",p.userId(),"questId",c.questId(),"exercise",exercise,"volume",volume))));
    }
}
