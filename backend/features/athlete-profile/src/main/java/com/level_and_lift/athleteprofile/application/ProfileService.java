package com.level_and_lift.athleteprofile.application;
import com.level_and_lift.athleteprofile.domain.*;
import com.level_and_lift.athleteprofile.ports.ProfileStore;
import java.util.Map;
public final class ProfileService {
    private final ProfileStore store;
    public ProfileService(ProfileStore store) { this.store = store; }
    public SportsProfile read(String owner) { return store.find(owner); }
    public SportsProfile update(String owner, Map<String,Object> input) { return store.save(ProfileValidation.parse(owner, input)); }
    public Map<String,Object> authorizedContext(String owner) { return read(owner).authorizedContext(); }
}
