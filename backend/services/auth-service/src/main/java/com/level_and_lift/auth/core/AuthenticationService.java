package com.level_and_lift.auth.core;
import com.level_and_lift.auth.ports.inbound.Authentication;
import com.level_and_lift.auth.ports.outbound.*;
import java.time.*;
import java.util.UUID;
import static com.level_and_lift.auth.core.AuthFailure.Kind.*;

public class AuthenticationService implements Authentication {
    private final Accounts accounts;
    private final Sessions sessions;
    private final Passwords passwords;
    private final Tokens tokens;
    private final RegistrationEvents events;
    private final Transactions transactions;
    private final Clock clock;
    public AuthenticationService(Accounts a, Sessions s, Passwords p, Tokens t, RegistrationEvents e, Transactions tx, Clock c) {
        accounts=a; sessions=s; passwords=p; tokens=t; events=e; transactions=tx; clock=c;
    }
    public Login register(String name, String password) {
        if (name == null || !name.trim().matches("[A-Za-z0-9_.-]{3,40}") || password == null || password.length()<8 || password.length()>128) throw new AuthFailure(INVALID_INPUT);
        String username=name.trim();
        // Hash before opening a database transaction; uniqueness is still enforced in PostgreSQL.
        String encoded=passwords.encode(password);
        return transactions.required(() -> {
            if (accounts.byUsername(username).isPresent()) throw new AuthFailure(DUPLICATE_NAME);
            var account=new Account(UUID.randomUUID().toString(),username,encoded,clock.instant());
            accounts.insert(account);
            events.append(new UserRegistered(UUID.randomUUID().toString(),account.id(),account.createdAt()));
            return issue(account);
        });
    }
    public Login login(String name, String password) {
        if (name==null || name.length()>255 || password==null || password.length()>128) throw new AuthFailure(BAD_CREDENTIALS);
        var account=accounts.byUsername(name.trim()).orElseThrow(() -> new AuthFailure(BAD_CREDENTIALS));
        if (!passwords.matches(password,account.passwordHash())) throw new AuthFailure(BAD_CREDENTIALS);
        return transactions.required(() -> issue(account));
    }
    private Login issue(Account account) {
        String raw=tokens.generate(); Instant now=clock.instant();
        sessions.insert(new Session(tokens.fingerprint(raw),account.id(),now,now.plus(Duration.ofHours(8)),null));
        return new Login(account.id(),account.username(),raw);
    }
    public Identity validate(String raw) {
        if (raw==null || !raw.matches("[A-Za-z0-9_-]{43}")) throw new AuthFailure(INVALID_SESSION);
        var session=sessions.byHash(tokens.fingerprint(raw)).filter(s -> s.activeAt(clock.instant())).orElseThrow(() -> new AuthFailure(INVALID_SESSION));
        var account=accounts.byId(session.userId()).orElseThrow(() -> new AuthFailure(INVALID_SESSION));
        return new Identity(account.id(),account.username());
    }
    public void logout(String raw) {
        validate(raw);
        if (!sessions.revoke(tokens.fingerprint(raw),clock.instant())) throw new AuthFailure(INVALID_SESSION);
    }
}
