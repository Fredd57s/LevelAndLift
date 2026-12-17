package com.level_and_lift.athleteprofile.ports;
import com.level_and_lift.athleteprofile.domain.SportsProfile;
public interface ProfileStore {
    SportsProfile find(String owner);
    SportsProfile save(SportsProfile profile);
}
