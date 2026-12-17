package com.level_and_lift.game.ports.outbound;
import com.level_and_lift.game.core.Model.Projection;
public interface ProgressStatus { Projection lookup(String userId); }
