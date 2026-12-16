package com.level_and_lift.auth.adapters.persistence;
import com.level_and_lift.auth.core.*;
import com.level_and_lift.auth.ports.outbound.Accounts;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.dao.DuplicateKeyException;
import java.sql.Timestamp;
import java.util.Optional;
public class JdbcAccounts implements Accounts {
    private final JdbcTemplate jdbc;
    public JdbcAccounts(JdbcTemplate jdbc) { this.jdbc=jdbc; }
    private Optional<Account> find(String column,String value) {
        return jdbc.query("SELECT id,username,password_hash,created_at FROM auth_users WHERE "+column+"=?",(rs,n) -> new Account(rs.getString(1),rs.getString(2),rs.getString(3),rs.getTimestamp(4).toInstant()),value).stream().findFirst();
    }
    public Optional<Account> byUsername(String username) { return find("username",username); }
    public Optional<Account> byId(String id) { return find("id",id); }
    public void insert(Account a) {
        try { jdbc.update("INSERT INTO auth_users(id,username,password_hash,created_at) VALUES(?,?,?,?)",a.id(),a.username(),a.passwordHash(),Timestamp.from(a.createdAt())); }
        catch (DuplicateKeyException e) { throw new AuthFailure(AuthFailure.Kind.DUPLICATE_NAME); }
    }
}
