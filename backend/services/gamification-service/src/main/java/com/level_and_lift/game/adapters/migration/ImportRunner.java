package com.level_and_lift.game.adapters.migration;
import com.level_and_lift.game.ports.outbound.*;
import org.springframework.stereotype.Component;
import org.springframework.boot.*;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import java.sql.DriverManager;
import java.time.Clock;
@Component
@ConditionalOnProperty(name="game.import-enabled",havingValue="true")
public class ImportRunner implements ApplicationRunner {
    private final LegacyPlayerImporter importer;private final String url,user,password;
    public ImportRunner(Store store,Transactions tx,JdbcTemplate jdbc,Clock clock,@Value("${LEGACY_DB_URL:}")String url,@Value("${LEGACY_DB_USER:}")String user,@Value("${LEGACY_DB_PASSWORD:}")String password){importer=new LegacyPlayerImporter(store,tx,jdbc,clock);this.url=url;this.user=user;this.password=password;}
    public void run(ApplicationArguments args)throws Exception{
        if(url.isBlank()||user.isBlank())throw new IllegalStateException("Configura la conexión legacy de solo lectura");
        try(var source=DriverManager.getConnection(url,user,password)){var result=importer.importFrom(source);System.out.printf("Importación confirmada: jugadores=%d recompensas históricas=%d días revisados=%d%n",result.players(),result.rewards(),result.reviewedDays());}
    }
}
