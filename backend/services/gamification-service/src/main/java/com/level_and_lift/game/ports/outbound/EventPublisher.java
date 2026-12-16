package com.level_and_lift.game.ports.outbound;
import com.level_and_lift.game.core.Model.Outgoing;
public interface EventPublisher { void publish(Outgoing event)throws Exception; }
