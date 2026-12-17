package com.level_and_lift.auth.ports.outbound;
import com.level_and_lift.auth.core.Account;
import java.util.Optional;
public interface Accounts {
    Optional<Account> byUsername(String username);
    Optional<Account> byId(String id);
    void insert(Account account);
}
