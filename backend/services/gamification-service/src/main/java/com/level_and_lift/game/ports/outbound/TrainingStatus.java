package com.level_and_lift.game.ports.outbound;
import com.level_and_lift.game.core.Model.Settlement;
public interface TrainingStatus { Settlement lookup(String userId,String questId); }
