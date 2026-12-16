package com.level_and_lift.auth.adapters.migration;
import com.level_and_lift.auth.core.*;
import com.level_and_lift.auth.ports.outbound.*;
import org.springframework.jdbc.core.JdbcTemplate;
import java.sql.*;
import java.time.Clock;
import java.util.UUID;

/** Explicit, transactional import from a read-only snapshot; never reads or exports tokens. */
public class LegacyAccountImporter {
    public record Result(int sourceCount,int inserted,int skipped) {}
    private final Accounts accounts; private final Passwords passwords; private final RegistrationEvents events;
    private final Transactions transactions; private final JdbcTemplate target; private final Clock clock;
    public LegacyAccountImporter(Accounts a,Passwords p,RegistrationEvents e,Transactions tx,JdbcTemplate target,Clock c) { accounts=a;passwords=p;events=e;transactions=tx;this.target=target;clock=c; }
    public Result importFrom(Connection source,boolean emitEvents) throws SQLException {
        source.setReadOnly(true);source.setAutoCommit(false);source.setTransactionIsolation(Connection.TRANSACTION_REPEATABLE_READ);
        try {
            return transactions.required(() -> {
                int count=0,inserted=0,skipped=0;
                try(var statement=source.prepareStatement("SELECT id,username,password FROM app_users ORDER BY id")) {
                    statement.setFetchSize(500);
                    try(var rows=statement.executeQuery()) {
                        while(rows.next()) {
                            count++;String id=rows.getString(1),name=rows.getString(2),hash=rows.getString(3);
                            // UUID is mandatory in the existing Gateway contract; do not silently replace legacy IDs.
                            try { if(!UUID.fromString(id).toString().equalsIgnoreCase(id))throw new IllegalArgumentException(); }
                            catch(RuntimeException e) { throw new IllegalStateException("Import aborted: source has an ID incompatible with the Gateway contract"); }
                            if(name==null || name.isBlank() || name.length()>255 || !name.equals(name.trim()) || !passwords.supported(hash))throw new IllegalStateException("Import aborted: source requires credential remediation");
                            var existing=accounts.byId(id);
                            if(existing.isPresent()) {
                                if(!existing.get().username().equals(name) || !existing.get().passwordHash().equals(hash))throw new IllegalStateException("Import aborted: destination account conflicts with source");
                                skipped++;continue;
                            }
                            if(accounts.byUsername(name).isPresent())throw new IllegalStateException("Import aborted: destination username belongs to another ID");
                            var now=clock.instant();accounts.insert(new Account(id,name,hash,now));inserted++;
                            if(emitEvents)events.append(new UserRegistered(UUID.randomUUID().toString(),id,now));
                        }
                    }
                }catch(SQLException e){throw new IllegalStateException("Could not read legacy accounts",e);}
                target.update("INSERT INTO auth_import_runs(id,completed_at,source_count,inserted_count,skipped_count) VALUES(?,?,?,?,?)",UUID.randomUUID().toString(),Timestamp.from(clock.instant()),count,inserted,skipped);
                return new Result(count,inserted,skipped);
            });
        } finally { source.rollback(); }
    }
}
