package com.level_and_lift.project.ports.outbound;
import java.util.Map;
@FunctionalInterface
public interface AuthorizedProfilePort { Map<String,Object> context(String userId); }
