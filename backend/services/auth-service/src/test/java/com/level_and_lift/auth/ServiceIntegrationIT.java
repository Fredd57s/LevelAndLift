package com.level_and_lift.auth;
import com.level_and_lift.auth.core.*;
import com.level_and_lift.auth.ports.outbound.*;
import com.level_and_lift.auth.adapters.messaging.*;
import com.level_and_lift.auth.adapters.migration.LegacyAccountImporter;
import org.junit.jupiter.api.*;
import org.springframework.boot.SpringApplication;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.jdbc.core.JdbcTemplate;
import org.flywaydb.core.Flyway;
import tools.jackson.databind.ObjectMapper;
import com.rabbitmq.client.*;
import java.net.*;
import java.net.http.*;
import java.nio.file.*;
import java.sql.*;
import java.time.*;
import java.util.*;
import java.util.concurrent.TimeUnit;
import static org.junit.jupiter.api.Assertions.*;

/** Real PostgreSQL + RabbitMQ + unmodified T01 Gateway. No production environment is used. */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class ServiceIntegrationIT {
    ConfigurableApplicationContext app; JdbcTemplate jdbc; ObjectMapper json=new ObjectMapper();
    Process gateway; String direct, edge; Path gatewayLog;
    final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();
    String env(String key){String v=System.getenv(key);if(v==null || v.isBlank())throw new IllegalStateException("Set "+key+" using scripts/verify.ps1");return v;}
    @BeforeAll void start()throws Exception {
        if(!env("AUTH_TEST_DB_URL").contains("/auth13_test"))throw new IllegalStateException("Refusing non-test database");
        startAuth(0);
        int gatewayPort;try(var socket=new java.net.ServerSocket(0)){gatewayPort=socket.getLocalPort();}
        edge="http://127.0.0.1:"+gatewayPort;gatewayLog=Path.of("target/gateway-integration.log").toAbsolutePath();
        gateway=new ProcessBuilder(Path.of(System.getProperty("java.home"),"bin","java").toString(),"-jar",env("AUTH_TEST_GATEWAY_JAR"),"--server.port="+gatewayPort,"--gateway.mode=services","--gateway.auth="+direct,"--gateway.validation-timeout=3s")
            .redirectErrorStream(true).redirectOutput(gatewayLog.toFile()).start();
        await(edge+"/health",60);
    }
    void startAuth(int port){
        var boot=new SpringApplication(AuthApplication.class);
        boot.setDefaultProperties(Map.of("spring.datasource.url",env("AUTH_TEST_DB_URL"),"spring.datasource.username",env("AUTH_TEST_DB_USER"),"spring.datasource.password",env("AUTH_TEST_DB_PASSWORD"),"spring.flyway.user",env("AUTH_TEST_DB_USER"),"spring.flyway.password",env("AUTH_TEST_DB_PASSWORD")));
        app=boot.run("--server.port="+port,"--auth.outbox.enabled=false","--spring.datasource.url="+env("AUTH_TEST_DB_URL"),"--spring.datasource.username="+env("AUTH_TEST_DB_USER"),"--spring.datasource.password="+env("AUTH_TEST_DB_PASSWORD"),"--spring.flyway.user="+env("AUTH_TEST_DB_USER"),"--spring.flyway.password="+env("AUTH_TEST_DB_PASSWORD"),"--spring.datasource.hikari.connection-timeout=1000","--auth.broker.host=127.0.0.1","--auth.broker.port="+env("AUTH_TEST_RABBIT_PORT"),"--auth.broker.username="+env("AUTH_TEST_RABBIT_USER"),"--auth.broker.password="+env("AUTH_TEST_RABBIT_PASSWORD"),"--auth.broker.virtual-host=levelandlift");
        direct="http://127.0.0.1:"+app.getEnvironment().getRequiredProperty("local.server.port");jdbc=app.getBean(JdbcTemplate.class);
    }
    @AfterAll void stop()throws Exception {if(gateway!=null){gateway.destroy();if(!gateway.waitFor(10,TimeUnit.SECONDS))gateway.destroyForcibly();}if(app!=null)app.close();}
    @BeforeEach void reset(){jdbc.update("DELETE FROM auth_sessions");jdbc.update("DELETE FROM auth_outbox");jdbc.update("DELETE FROM auth_users");jdbc.update("DELETE FROM auth_import_runs");jdbc.execute("DROP TABLE IF EXISTS app_users");}
    HttpResponse<String> call(String base,String method,String path,String token,String body)throws Exception {
        var r=HttpRequest.newBuilder(URI.create(base+path)).timeout(Duration.ofSeconds(15)).header("Content-Type","application/json").header("X-User-Id","untrusted");
        if(token!=null)r.header("Authorization","Bearer "+token);
        r.method(method,body==null?HttpRequest.BodyPublishers.noBody():HttpRequest.BodyPublishers.ofString(body));return http.send(r.build(),HttpResponse.BodyHandlers.ofString());
    }
    Map<?,?> map(HttpResponse<String> r){return json.readValue(r.body(),Map.class);}
    Map<?,?> register(String name)throws Exception {var r=call(edge,"POST","/api/auth/register",null,"{\"username\":\""+name+"\",\"password\":\"training-password\"}");assertEquals(201,r.statusCode());return map(r);}
    void await(String url,int seconds)throws Exception {long end=System.nanoTime()+Duration.ofSeconds(seconds).toNanos();while(System.nanoTime()<end){try{if(http.send(HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(2)).GET().build(),HttpResponse.BodyHandlers.discarding()).statusCode()==200)return;}catch(Exception ignored){}Thread.sleep(300);}throw new AssertionError("Test service did not become ready: "+url);}
    @Test @Order(1) void gatewayRegistrationLoginDuplicateExpirationAndLogout()throws Exception {
        var a=register("athlete_a");var b=register("athlete_b");String token=(String)a.get("token");
        var login=call(edge,"POST","/api/auth/login",null,"{\"username\":\"athlete_a\",\"password\":\"training-password\"}");assertEquals(200,login.statusCode());assertEquals(a.get("id"),map(login).get("id"));
        assertEquals(409,call(edge,"POST","/api/auth/register",null,"{\"username\":\"athlete_a\",\"password\":\"training-password\"}").statusCode());
        assertEquals(401,call(edge,"POST","/api/auth/login",null,"{\"username\":\"athlete_a\",\"password\":\"wrong\"}").statusCode());
        assertEquals(400,call(edge,"POST","/api/auth/register",null,"{\"username\":\"x\",\"password\":\"weak\"}").statusCode());
        var identity=call(direct,"GET","/internal/auth/validate",token,null);assertEquals(200,identity.statusCode());assertEquals(a.get("id"),map(identity).get("userId"));
        assertEquals(404,call(edge,"GET","/internal/auth/validate",token,null).statusCode());
        assertEquals(401,call(direct,"GET","/internal/auth/validate",token+",extra",null).statusCode());
        assertEquals(204,call(edge,"POST","/api/auth/logout",token,null).statusCode());
        assertEquals(401,call(edge,"POST","/api/auth/logout",token,null).statusCode());
        assertEquals(200,call(direct,"GET","/internal/auth/validate",(String)b.get("token"),null).statusCode());
        jdbc.update("UPDATE auth_sessions SET created_at=?,expires_at=? WHERE user_id=?",Timestamp.from(Instant.now().minusSeconds(7200)),Timestamp.from(Instant.now().minusSeconds(1)),b.get("id"));
        assertEquals(401,call(edge,"POST","/api/auth/logout",(String)b.get("token"),null).statusCode());
    }
    com.rabbitmq.client.Connection broker()throws Exception {
        var f=new ConnectionFactory();f.setHost("127.0.0.1");f.setPort(Integer.parseInt(env("AUTH_TEST_RABBIT_PORT")));f.setUsername(env("AUTH_TEST_RABBIT_USER"));f.setPassword(env("AUTH_TEST_RABBIT_PASSWORD"));f.setVirtualHost("levelandlift");f.setConnectionTimeout(2000);f.setAutomaticRecoveryEnabled(false);return f.newConnection();
    }
    String bind()throws Exception {try(var c=broker();var ch=c.createChannel()){ch.exchangeDeclare("levelandlift.events","topic",true);String q="t14-contract-"+UUID.randomUUID();ch.queueDeclare(q,true,false,false,null);ch.queueBind(q,"levelandlift.events","user.registered");return q;}}
    OutboxPublisher worker(){return new OutboxPublisher(jdbc,app.getBean(Transactions.class),app.getBean(EventPublisher.class),app.getBean(Clock.class));}
    @Test @Order(2) void brokerFailureRetainsEventAndRestartDeliversPersistentContract()throws Exception {
        String queue=bind();String rabbit=env("AUTH_TEST_RABBIT_CONTAINER");docker("stop",rabbit);
        try {
            var account=register("broker_outage");assertEquals(1,jdbc.queryForObject("SELECT COUNT(*) FROM auth_users",Integer.class));
            assertTrue(worker().publishOne());assertEquals(1,jdbc.queryForObject("SELECT COUNT(*) FROM auth_outbox WHERE published_at IS NULL",Integer.class));
            String id=jdbc.queryForObject("SELECT event_id FROM auth_outbox",String.class);
            docker("start",rabbit);awaitBroker();jdbc.update("UPDATE auth_outbox SET next_attempt_at=?",Timestamp.from(Instant.now().minusSeconds(1)));
            assertTrue(worker().publishOne());assertFalse(worker().publishOne());
            try(var c=broker();var ch=c.createChannel()){
                var first=ch.basicGet(queue,false);assertNotNull(first);assertEquals(2,first.getProps().getDeliveryMode());assertEquals("user.registered",first.getEnvelope().getRoutingKey());
                var body=new String(first.getBody(),java.nio.charset.StandardCharsets.UTF_8);var event=json.readValue(body,Map.class);
                assertEquals(id,event.get("eventId"));assertEquals("auth-service",event.get("source"));assertEquals(1,((Number)event.get("version")).intValue());assertEquals(account.get("id"),((Map<?,?>)event.get("data")).get("userId"));assertEquals(1,((Map<?,?>)event.get("data")).size());
                assertFalse(body.contains((String)account.get("token")));assertFalse(body.contains("password"));assertFalse(body.contains("broker_outage"));
                // Close without ack: broker must redeliver, retaining eventId.
            }
            try(var c=broker();var ch=c.createChannel()){
                var redelivered=ch.basicGet(queue,false);assertNotNull(redelivered);assertTrue(redelivered.getEnvelope().isRedeliver());assertEquals(id,json.readValue(redelivered.getBody(),Map.class).get("eventId"));ch.basicAck(redelivered.getEnvelope().getDeliveryTag(),false);
            }
            assertEquals(0,jdbc.queryForObject("SELECT COUNT(*) FROM auth_outbox WHERE published_at IS NULL",Integer.class));
        }finally{docker("start",rabbit);awaitBroker();}
    }
    @Test @Order(3) void missingRoutingKeepsOutboxPending()throws Exception {
        // Previous durable test queues remain bound; remove only the disposable test vhost's queues.
        try(var c=broker();var ch=c.createChannel()) {
            // A dedicated exchange has no bindings and proves mandatory return handling without disturbing queues.
            var unused=new com.level_and_lift.auth.adapters.messaging.RabbitEventPublisher("127.0.0.1",Integer.parseInt(env("AUTH_TEST_RABBIT_PORT")),env("AUTH_TEST_RABBIT_USER"),env("AUTH_TEST_RABBIT_PASSWORD"),"levelandlift","unroutable-"+UUID.randomUUID(),json);
            register("unrouted");var worker=new OutboxPublisher(jdbc,app.getBean(Transactions.class),unused,app.getBean(Clock.class));
            assertTrue(worker.publishOne());assertEquals(1,jdbc.queryForObject("SELECT COUNT(*) FROM auth_outbox WHERE published_at IS NULL",Integer.class));
        }
    }
    @Test @Order(4) void sessionSurvivesAuthRestart()throws Exception {
        var login=register("restart");int port=URI.create(direct).getPort();app.close();startAuth(port);
        assertEquals(200,call(direct,"GET","/internal/auth/validate",(String)login.get("token"),null).statusCode());
        assertEquals(204,call(edge,"POST","/api/auth/logout",(String)login.get("token"),null).statusCode());
    }
    @Test @Order(5) void importAndSchemaUpgradePreserveIdsAndHashes()throws Exception {
        jdbc.execute("CREATE TABLE app_users(id VARCHAR(255) PRIMARY KEY,username VARCHAR(255),password VARCHAR(512))");jdbc.update("INSERT INTO app_users VALUES(?,?,?)",AuthenticationTest.LEGACY_ID,"migrated",AuthenticationTest.LEGACY_HASH);
        var importer=new LegacyAccountImporter(app.getBean(Accounts.class),app.getBean(Passwords.class),app.getBean(RegistrationEvents.class),app.getBean(Transactions.class),jdbc,app.getBean(Clock.class));
        try(var source=DriverManager.getConnection(env("AUTH_TEST_DB_URL"),env("AUTH_TEST_DB_USER"),env("AUTH_TEST_DB_PASSWORD"))){assertEquals(1,importer.importFrom(source,false).inserted());}
        try(var source=DriverManager.getConnection(env("AUTH_TEST_DB_URL"),env("AUTH_TEST_DB_USER"),env("AUTH_TEST_DB_PASSWORD"))){assertEquals(1,importer.importFrom(source,false).skipped());}
        var login=call(edge,"POST","/api/auth/login",null,"{\"username\":\"migrated\",\"password\":\"legacy-password123\"}");assertEquals(200,login.statusCode());assertEquals(AuthenticationTest.LEGACY_ID,map(login).get("id"));assertEquals(AuthenticationTest.LEGACY_HASH,jdbc.queryForObject("SELECT password_hash FROM auth_users",String.class));
        String schema="upgrade_"+UUID.randomUUID().toString().replace("-","");
        Flyway.configure().dataSource(env("AUTH_TEST_DB_URL"),env("AUTH_TEST_DB_USER"),env("AUTH_TEST_DB_PASSWORD")).schemas(schema).defaultSchema(schema).target("1").load().migrate();
        jdbc.update("INSERT INTO "+schema+".auth_users VALUES(?,?,?,?)",AuthenticationTest.LEGACY_ID,"migrated",AuthenticationTest.LEGACY_HASH,Timestamp.from(Instant.now()));
        Flyway.configure().dataSource(env("AUTH_TEST_DB_URL"),env("AUTH_TEST_DB_USER"),env("AUTH_TEST_DB_PASSWORD")).schemas(schema).defaultSchema(schema).load().migrate();assertEquals(AuthenticationTest.LEGACY_HASH,jdbc.queryForObject("SELECT password_hash FROM "+schema+".auth_users",String.class));
    }
    @Test @Order(6) void databaseOutageMakesHealthAndGatewayFailClosed()throws Exception {
        var login=register("db_outage");String pg=env("AUTH_TEST_PG_CONTAINER");docker("stop",pg);
        try { assertEquals(503,call(direct,"GET","/health",null,null).statusCode());assertEquals(503,call(edge,"POST","/api/auth/logout",(String)login.get("token"),null).statusCode()); }
        finally {docker("start",pg);await(direct+"/health",60);}
    }
    void docker(String action,String container)throws Exception {
        if(!container.startsWith("level-auth13-"))throw new IllegalArgumentException("Not a test-owned container");
        var p=new ProcessBuilder("docker",action,container).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD).start();assertTrue(p.waitFor(60,TimeUnit.SECONDS));assertEquals(0,p.exitValue());
    }
    void awaitBroker()throws Exception {long end=System.nanoTime()+Duration.ofSeconds(60).toNanos();while(System.nanoTime()<end){try(var c=broker()){return;}catch(Exception ignored){}Thread.sleep(500);}throw new AssertionError("Test broker not ready");}
}
