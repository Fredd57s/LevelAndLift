package com.level_and_lift.auth.adapters.migration;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import com.level_and_lift.auth.ports.outbound.*;
import java.sql.DriverManager;
import java.time.Clock;
@Component
@ConditionalOnProperty(name="auth.import.enabled",havingValue="true")
public class LegacyImportRunner implements ApplicationRunner {
    private final LegacyAccountImporter importer;private final String url,user,password;private final boolean emit;
    public LegacyImportRunner(Accounts a,Passwords p,RegistrationEvents e,Transactions tx,JdbcTemplate jdbc,Clock clock,
        @Value("${LEGACY_DB_URL:}")String url,@Value("${LEGACY_DB_USER:}")String user,@Value("${LEGACY_DB_PASSWORD:}")String password,@Value("${AUTH_IMPORT_EMIT_EVENTS:false}")boolean emit) {
        importer=new LegacyAccountImporter(a,p,e,tx,jdbc,clock);this.url=url;this.user=user;this.password=password;this.emit=emit;
    }
    public void run(ApplicationArguments args)throws Exception {
        if(url.isBlank() || user.isBlank())throw new IllegalStateException("Configure the read-only legacy connection before importing");
        try(var source=DriverManager.getConnection(url,user,password)) {
            var result=importer.importFrom(source,emit);
            System.out.printf("Legacy account import committed: source=%d inserted=%d unchanged=%d%n",result.sourceCount(),result.inserted(),result.skipped());
        }
    }
}
