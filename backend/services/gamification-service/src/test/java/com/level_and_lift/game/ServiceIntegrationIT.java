package com.level_and_lift.game;
import com.level_and_lift.game.core.*;
import com.level_and_lift.game.core.Model.*;
import com.level_and_lift.game.ports.inbound.Gamification;
import com.level_and_lift.game.ports.outbound.*;
import com.level_and_lift.game.adapters.messaging.*;
import com.level_and_lift.game.adapters.migration.LegacyPlayerImporter;
import org.junit.jupiter.api.*;
import org.springframework.boot.SpringApplication;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.jdbc.core.JdbcTemplate;
import org.flywaydb.core.Flyway;
import tools.jackson.databind.ObjectMapper;
import com.rabbitmq.client.*;
import com.sun.net.httpserver.HttpServer;
import java.net.*;
import java.net.http.*;
import java.nio.file.*;
import java.sql.*;
import java.time.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.BooleanSupplier;
import static org.junit.jupiter.api.Assertions.*;
/** Real PostgreSQL/RabbitMQ, T13 and Gateway. T03/T15 HTTP endpoints are contract simulators. */
@TestInstance(TestInstance.Lifecycle.PER_CLASS) @TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class ServiceIntegrationIT {
    ConfigurableApplicationContext app;JdbcTemplate jdbc;Gamification game;EventCodec codec;
    Process auth,gateway;HttpServer peers;String direct,edge,authUrl,peerUrl;int authPort,gatewayPort;
    final ObjectMapper json=new ObjectMapper();final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build();
    final Map<String,Map<String,Object>> settlements=new ConcurrentHashMap<>(),projections=new ConcurrentHashMap<>();
    String env(String key){String v=System.getenv(key);if(v==null||v.isBlank())throw new IllegalStateException("Use scripts/verify.ps1: "+key);return v;}
    int port()throws Exception{try(var s=new java.net.ServerSocket(0)){return s.getLocalPort();}}
    @BeforeAll void start()throws Exception{
        if(!env("GAME_TEST_DB_URL").contains("/game14_test"))throw new IllegalStateException("Refusing non-test database");
        peers=HttpServer.create(new InetSocketAddress("127.0.0.1",0),0);peers.createContext("/",exchange->{
            if(!env("GAME_TEST_INTERNAL_TOKEN").equals(exchange.getRequestHeaders().getFirst("X-Service-Token"))){exchange.sendResponseHeaders(403,-1);exchange.close();return;}
            String path=exchange.getRequestURI().getPath();var body=path.startsWith("/internal/training/")?settlements.get(path):projections.get(path);
            byte[] bytes=json.writeValueAsBytes(body==null?Map.of("message","not available"):body);exchange.getResponseHeaders().add("Content-Type","application/json");exchange.sendResponseHeaders(body==null?503:200,bytes.length);exchange.getResponseBody().write(bytes);exchange.close();
        });peers.start();peerUrl="http://127.0.0.1:"+peers.getAddress().getPort();
        authPort=port();authUrl="http://127.0.0.1:"+authPort;
        auth=child("auth-integration.log",env("GAME_TEST_AUTH_JAR"),"--server.port="+authPort,"--spring.datasource.url="+env("GAME_TEST_AUTH_DB_URL"),"--spring.datasource.username="+env("GAME_TEST_DB_USER"),"--spring.datasource.password="+env("GAME_TEST_DB_PASSWORD"),"--spring.flyway.user="+env("GAME_TEST_DB_USER"),"--spring.flyway.password="+env("GAME_TEST_DB_PASSWORD"),"--auth.broker.host=127.0.0.1","--auth.broker.port="+env("GAME_TEST_RABBIT_PORT"),"--auth.broker.username="+env("GAME_TEST_RABBIT_USER"),"--auth.broker.password="+env("GAME_TEST_RABBIT_PASSWORD"),"--spring.datasource.hikari.connection-timeout=1000");
        awaitHttp(authUrl+"/health");startGame(0);
        gatewayPort=port();edge="http://127.0.0.1:"+gatewayPort;
        gateway=child("gateway-integration.log",env("GAME_TEST_GATEWAY_JAR"),"--server.port="+gatewayPort,"--gateway.mode=services","--gateway.auth="+authUrl,"--gateway.gamification="+direct,"--gateway.validation-timeout=3s");awaitHttp(edge+"/health");
    }
    Process child(String log,String jar,String... args)throws Exception{var command=new ArrayList<>(List.of(Path.of(System.getProperty("java.home"),"bin","java").toString(),"-jar",jar));command.addAll(List.of(args));return new ProcessBuilder(command).redirectErrorStream(true).redirectOutput(Path.of("target",log).toFile()).start();}
    void startGame(int port){
        app=new SpringApplication(GameApplication.class).run("--server.port="+port,"--spring.datasource.url="+env("GAME_TEST_DB_URL"),"--spring.datasource.username="+env("GAME_TEST_DB_USER"),"--spring.datasource.password="+env("GAME_TEST_DB_PASSWORD"),"--spring.flyway.user="+env("GAME_TEST_DB_USER"),"--spring.flyway.password="+env("GAME_TEST_DB_PASSWORD"),"--spring.datasource.hikari.connection-timeout=1000","--game.auth-url="+authUrl,"--game.training-url="+peerUrl,"--game.progress-url="+peerUrl,"--game.internal-token="+env("GAME_TEST_INTERNAL_TOKEN"),"--game.broker.host=127.0.0.1","--game.broker.port="+env("GAME_TEST_RABBIT_PORT"),"--game.broker.user="+env("GAME_TEST_RABBIT_USER"),"--game.broker.password="+env("GAME_TEST_RABBIT_PASSWORD"),"--game.reconcile-enabled=false");
        direct="http://127.0.0.1:"+app.getEnvironment().getProperty("local.server.port");jdbc=app.getBean(JdbcTemplate.class);game=app.getBean(Gamification.class);codec=app.getBean(EventCodec.class);
    }
    void stop(Process process)throws Exception{if(process!=null){process.destroy();if(!process.waitFor(10,TimeUnit.SECONDS))process.destroyForcibly();}}
    @AfterAll void stop()throws Exception{if(app!=null)app.close();stop(gateway);stop(auth);if(peers!=null)peers.stop(0);}
    void await(BooleanSupplier check,int seconds){long until=System.nanoTime()+Duration.ofSeconds(seconds).toNanos();Throwable last=null;while(System.nanoTime()<until){try{if(check.getAsBoolean())return;}catch(Throwable e){last=e;}try{Thread.sleep(200);}catch(InterruptedException e){Thread.currentThread().interrupt();throw new AssertionError(e);}}throw new AssertionError("Condition did not complete",last);}
    void awaitHttp(String url){await(()->{try{return http.send(HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(2)).GET().build(),HttpResponse.BodyHandlers.discarding()).statusCode()==200;}catch(Exception e){return false;}},90);}
    HttpResponse<String> call(String base,String method,String path,String token,String body,boolean internal)throws Exception{
        var r=HttpRequest.newBuilder(URI.create(base+path)).timeout(Duration.ofSeconds(15)).header("Content-Type","application/json").header("X-User-Id",UUID.randomUUID().toString());if(token!=null)r.header("Authorization","Bearer "+token);if(internal)r.header("X-Service-Token",env("GAME_TEST_INTERNAL_TOKEN"));r.method(method,body==null?HttpRequest.BodyPublishers.noBody():HttpRequest.BodyPublishers.ofString(body));return http.send(r.build(),HttpResponse.BodyHandlers.ofString());
    }
    Map<?,?> map(HttpResponse<String> result){return json.readValue(result.body(),Map.class);}
    Map<?,?> register()throws Exception{var result=call(edge,"POST","/api/auth/register",null,json.writeValueAsString(Map.of("username","test_"+UUID.randomUUID().toString().substring(0,25),"password","test-password123")),false);assertEquals(201,result.statusCode(),result.body());var data=map(result);String user=(String)data.get("id");await(()->jdbc.queryForObject("SELECT COUNT(*) FROM game_players WHERE user_id=?",Integer.class,user)==1,30);return data;}
    String id(Map<?,?> a){return (String)a.get("id");}String token(Map<?,?> a){return (String)a.get("token");}
    int scalar(String sql,Object... params){return jdbc.queryForObject(sql,Integer.class,params);}
    Map<String,Object> event(String type,String user,Map<String,Object> extras){var data=new HashMap<String,Object>(extras);data.put("userId",user);return new HashMap<>(Map.of("eventId",UUID.randomUUID().toString(),"eventType",type,"version",1,"occurredAt",Instant.now().toString(),"source",type.startsWith("training.")?"training-service":type.startsWith("progress.")?"progress-service":"auth-service","data",data));}
    Map<String,Object> completed(String user,String quest,int xp,double weight){return event("training.completed",user,Map.of("questId",quest,"revision",1,"scheduledDate",LocalDate.now(Model.ZONE).toString(),"completedAt",Instant.now().toString(),"baseXp",xp,"completionRate",1.0,"exercises",List.of(Map.of("name"," Squat ","sets",3,"reps",10,"weightKg",weight,"targetSets",3))));}
    void consume(Map<String,Object> event){game.consume(codec.decode(json.writeValueAsBytes(event)));}
    void reserve(String user,String quest)throws Exception{var r=call(direct,"PUT","/internal/gamification/reservations/"+quest,null,json.writeValueAsString(Map.of("userId",user)),true);assertEquals(200,r.statusCode(),r.body());}
    com.rabbitmq.client.Connection broker()throws Exception{var f=new ConnectionFactory();f.setHost("127.0.0.1");f.setPort(Integer.parseInt(env("GAME_TEST_RABBIT_PORT")));f.setUsername(env("GAME_TEST_RABBIT_USER"));f.setPassword(env("GAME_TEST_RABBIT_PASSWORD"));f.setVirtualHost("levelandlift");f.setConnectionTimeout(1000);return f.newConnection();}
    void publish(Map<String,Object> event)throws Exception{try(var c=broker();var ch=c.createChannel()){ch.exchangeDeclare("levelandlift.events","topic",true);ch.confirmSelect();ch.basicPublish("levelandlift.events",(String)event.get("eventType"),true,new AMQP.BasicProperties.Builder().deliveryMode(2).messageId((String)event.get("eventId")).contentType("application/json").build(),json.writeValueAsBytes(event));ch.waitForConfirmsOrDie(5000);}}
    String outgoingQueue()throws Exception{try(var c=broker();var ch=c.createChannel()){String q="notification-contract-"+UUID.randomUUID();ch.exchangeDeclare("levelandlift.events","topic",true);ch.queueDeclare(q,true,false,false,null);ch.queueBind(q,"levelandlift.events","player.#");return q;}}
    void docker(String action,String name)throws Exception{if(!name.startsWith("level-game14-"))throw new IllegalArgumentException();var p=new ProcessBuilder("docker",action,name).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD).start();assertTrue(p.waitFor(60,TimeUnit.SECONDS));assertEquals(0,p.exitValue());}
    @Test @Order(1) void realRegistrationAndIdentityThroughGateway()throws Exception{
        var a=register();var b=register();String user=id(a);
        var stats=call(edge,"GET","/api/player/stats?userId="+id(b),token(a),null,false);assertEquals(200,stats.statusCode());assertEquals(user,map(stats).get("userId"));assertEquals(1,((Number)map(stats).get("level")).intValue());assertEquals(100,((Number)map(stats).get("hp")).intValue());
        assertEquals(401,call(direct,"GET","/api/player/stats",null,null,false).statusCode());assertEquals(403,call(direct,"PUT","/internal/gamification/reservations/"+UUID.randomUUID(),null,"{\"userId\":\""+user+"\"}",false).statusCode());assertEquals(404,call(edge,"PUT","/internal/gamification/reservations/"+UUID.randomUUID(),token(a),"{}",true).statusCode());
        assertEquals(204,call(edge,"POST","/api/auth/logout",token(a),null,false).statusCode());assertEquals(401,call(direct,"GET","/api/player/stats",token(a),null,false).statusCode());
        assertEquals(200,call(edge,"GET","/api/player/stats",token(b),null,false).statusCode());
    }
    @Test @Order(2) void rewardsRecordsAndHpReservationAreIdempotent()throws Exception{
        var a=register();String user=id(a),q=UUID.randomUUID().toString();jdbc.update("UPDATE game_players SET hp=0 WHERE user_id=?",user);
        assertEquals(409,call(direct,"PUT","/internal/gamification/reservations/"+q,null,"{\"userId\":\""+user+"\"}",true).statusCode());
        assertEquals(25,((Number)map(call(edge,"POST","/api/player/recover",token(a),null,false)).get("hp")).intValue());assertEquals(409,call(edge,"POST","/api/player/recover",token(a),null,false).statusCode());
        reserve(user,q);var authorization=call(direct,"PUT","/internal/gamification/reservations/"+q,null,"{\"userId\":\""+user+"\"}",true);assertEquals(Model.stableId("reservation:"+q),map(authorization).get("reservationId"));
        jdbc.update("UPDATE game_players SET hp=0 WHERE user_id=?",user);var first=completed(user,q,100,20);publish(first);publish(first);await(()->scalar("SELECT COUNT(*) FROM game_rewards WHERE quest_id=?",q)==1,20);assertEquals(100,game.stats(user).xp());assertEquals(0,game.stats(user).totalPersonalRecords());
        first.put("eventId",UUID.randomUUID().toString());publish(first);await(()->scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",first.get("eventId"))==1,20);assertEquals(100,game.stats(user).xp());
        jdbc.update("UPDATE game_players SET hp=50 WHERE user_id=?",user);String q2=UUID.randomUUID().toString();reserve(user,q2);publish(completed(user,q2,100,30));await(()->scalar("SELECT COUNT(*) FROM game_rewards WHERE quest_id=?",q2)==1,20);assertEquals(250,game.stats(user).xp());assertEquals(1,game.stats(user).totalPersonalRecords());
        assertEquals(409,call(direct,"DELETE","/internal/gamification/reservations/"+q2+"?userId="+user,null,null,true).statusCode());
    }
    @Test @Order(3) void concurrentBusinessRetriesApplyOneRewardAndOneMissedDay()throws Exception{
        var a=register();String user=id(a),q=UUID.randomUUID().toString();reserve(user,q);var base=completed(user,q,100,20);var tasks=new ArrayList<Callable<Void>>();
        for(int i=0;i<12;i++){var e=new HashMap<>(base);e.put("eventId",UUID.randomUUID().toString());tasks.add(()->{consume(e);return null;});}
        try(var pool=Executors.newFixedThreadPool(6)){for(var f:pool.invokeAll(tasks))f.get();}assertEquals(100,game.stats(user).xp());assertEquals(1,scalar("SELECT COUNT(*) FROM game_rewards WHERE user_id=?",user));
        tasks.clear();String day=LocalDate.now(Model.ZONE).minusDays(1).toString();for(int i=0;i<12;i++){var e=event("progress.missed",user,Map.of("scheduledDate",day));tasks.add(()->{consume(e);return null;});}
        try(var pool=Executors.newFixedThreadPool(6)){for(var f:pool.invokeAll(tasks))f.get();}assertEquals(85,game.stats(user).hp());assertEquals(1,scalar("SELECT COUNT(*) FROM game_missed_days WHERE user_id=?",user));
        var changed=new HashMap<>(base);var data=new HashMap<>((Map<String,Object>)base.get("data"));data.put("baseXp",999);changed.put("data",data);changed.put("eventId",UUID.randomUUID().toString());assertThrows(GameFailure.class,()->consume(changed));assertEquals(100,game.stats(user).xp());assertEquals(0,scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",changed.get("eventId")));
    }
    @Test @Order(4) void brokerOutageRetainsOutboxThenStablePersistentEventsAreRedelivered()throws Exception{
        var a=register();String user=id(a),q=UUID.randomUUID().toString(),queue=outgoingQueue(),rabbit=env("GAME_TEST_RABBIT_CONTAINER");reserve(user,q);jdbc.update("UPDATE game_players SET xp=990 WHERE user_id=?",user);app.getBean(Store.class).record(user,"squat",300);
        await(()->scalar("SELECT COUNT(*) FROM game_outbox WHERE published_at IS NULL")==0,30);try(var c=broker();var ch=c.createChannel()){ch.queuePurge(queue);}
        docker("stop",rabbit);
        try{consume(completed(user,q,10,20));assertEquals(2,game.stats(user).level());assertEquals(5,game.stats(user).xp());assertEquals(2,scalar("SELECT COUNT(*) FROM game_outbox WHERE data_json LIKE ? AND published_at IS NULL","%"+user+"%"));docker("start",rabbit);await(()->{try(var c=broker()){return true;}catch(Exception e){return false;}},60);
            jdbc.update("UPDATE game_outbox SET next_attempt_at=? WHERE published_at IS NULL",Timestamp.from(Instant.now().minusSeconds(1)));await(()->scalar("SELECT COUNT(*) FROM game_outbox WHERE data_json LIKE ? AND published_at IS NULL","%"+user+"%")==0,30);
            String eventId;try(var c=broker();var ch=c.createChannel()){var message=ch.basicGet(queue,false);assertNotNull(message);assertEquals(2,message.getProps().getDeliveryMode());var data=json.readValue(message.getBody(),Map.class);eventId=(String)data.get("eventId");assertEquals("gamification-service",data.get("source"));assertTrue(Set.of("player.level-up","player.record").contains(data.get("eventType")));assertEquals(user,((Map<?,?>)data.get("data")).get("userId"));assertFalse(new String(message.getBody()).contains(token(a)));}
            try(var c=broker();var ch=c.createChannel()){var redelivery=ch.basicGet(queue,false);assertNotNull(redelivery);assertTrue(redelivery.getEnvelope().isRedeliver());assertEquals(eventId,json.readValue(redelivery.getBody(),Map.class).get("eventId"));ch.basicAck(redelivery.getEnvelope().getDeliveryTag(),false);}
        }finally{docker("start",rabbit);await(()->{try(var c=broker()){return true;}catch(Exception e){return false;}},60);}
    }
    @Test @Order(5) void incompatibleDeliveryIsIsolatedAndFollowingValidEventAdvances()throws Exception{
        var a=register();String user=id(a);var invalid=event("progress.missed",user,Map.of("scheduledDate",LocalDate.now(Model.ZONE).minusDays(1).toString()));invalid.put("version",99);publish(invalid);publish(event("progress.missed",user,Map.of("scheduledDate",LocalDate.now(Model.ZONE).minusDays(1).toString())));await(()->game.stats(user).hp()==85,20);await(()->{try(var c=broker();var ch=c.createChannel()){return ch.queueDeclarePassive(EventConsumer.FAILED).getMessageCount()>=1;}catch(Exception e){return false;}},20);
        try(var c=broker();var ch=c.createChannel()){var failed=ch.basicGet(EventConsumer.FAILED,true);assertNotNull(failed);assertEquals(invalid.get("eventId"),failed.getProps().getMessageId());assertEquals(0,scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",invalid.get("eventId")));}
    }
    @Test @Order(6) void missingPlayerRetriesThreeTimesBeforeDurableFailure()throws Exception{
        String user=UUID.randomUUID().toString();var e=event("progress.missed",user,Map.of("scheduledDate",LocalDate.now(Model.ZONE).minusDays(1).toString()));publish(e);
        await(()->{try(var c=broker();var ch=c.createChannel()){return ch.queueDeclarePassive(EventConsumer.FAILED).getMessageCount()>=1;}catch(Exception ex){return false;}},45);
        try(var c=broker();var ch=c.createChannel()){var failed=ch.basicGet(EventConsumer.FAILED,true);assertNotNull(failed);assertEquals(e.get("eventId"),failed.getProps().getMessageId());assertEquals(4,((Number)failed.getProps().getHeaders().get("game-retry-count")).intValue());assertEquals(0,scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",e.get("eventId")));}
    }
    @Test @Order(7) void stateAndDailyRecoverySurviveProcessContextRestart()throws Exception{
        var a=register();String user=id(a);consume(event("progress.missed",user,Map.of("scheduledDate",LocalDate.now(Model.ZONE).minusDays(1).toString())));game.recover(user);int port=URI.create(direct).getPort();app.close();startGame(port);assertEquals(100,game.stats(user).hp());assertThrows(GameFailure.class,()->game.recover(user));assertEquals(200,call(edge,"GET","/api/player/stats",token(a),null,false).statusCode());
    }
    @Test @Order(8) void migrationPreservesStatsAndHistoricalRewardAndInactivityMarkers()throws Exception{
        String user=UUID.randomUUID().toString(),quest=UUID.randomUUID().toString(),schema="legacy_"+UUID.randomUUID().toString().replace("-","");String day=LocalDate.now(Model.ZONE).minusDays(2).toString();
        jdbc.execute("CREATE SCHEMA "+schema);jdbc.execute("CREATE TABLE "+schema+".players(id VARCHAR PRIMARY KEY,player_level INT,current_xp INT,current_hp INT,rank VARCHAR,total_personal_records INT,streak_days INT,last_workout_date DATE,last_recovery_date DATE)");jdbc.execute("CREATE TABLE "+schema+".routine_quests(id VARCHAR PRIMARY KEY,owner_id VARCHAR,status VARCHAR,base_xp INT,scheduled_date DATE,completed_at TIMESTAMPTZ,inactivity_reviewed BOOLEAN)");jdbc.execute("CREATE TABLE "+schema+".quest_exercises(quest_id VARCHAR,exercise_name VARCHAR,completed_sets INT,completed_reps INT,completed_weight_kg DOUBLE PRECISION)");
        jdbc.update("INSERT INTO "+schema+".players VALUES(?,5,123,40,'ATHLETE',4,3,?::date,?::date)",user,day,day);jdbc.update("INSERT INTO "+schema+".routine_quests VALUES(?,?,'COMPLETED',1000,?::date,?,TRUE)",quest,user,day,Timestamp.from(Instant.now().minusSeconds(172800)));jdbc.update("INSERT INTO "+schema+".quest_exercises VALUES(?,'Squat',3,10,20)",quest);
        var importer=new LegacyPlayerImporter(app.getBean(Store.class),app.getBean(Transactions.class),jdbc,app.getBean(Clock.class));
        try(var source=DriverManager.getConnection(env("GAME_TEST_DB_URL"),env("GAME_TEST_DB_USER"),env("GAME_TEST_DB_PASSWORD"))){source.setSchema(schema);assertEquals(1,importer.importFrom(source).players());}
        var original=game.stats(user);try(var source=DriverManager.getConnection(env("GAME_TEST_DB_URL"),env("GAME_TEST_DB_USER"),env("GAME_TEST_DB_PASSWORD"))){source.setSchema(schema);assertEquals(1,importer.importFrom(source).rewards());}assertEquals(original,game.stats(user));assertEquals(123,original.xp());assertEquals(4,original.totalPersonalRecords());assertEquals(40,original.hp());assertEquals(LocalDate.parse(day),original.lastRecoveryDate());
        String staged="00000000-0000-0000-0000-000000000001";jdbc.update("INSERT INTO "+schema+".players VALUES(?,1,0,100,'NOVICE',0,0,NULL,NULL)",staged);jdbc.update("INSERT INTO "+schema+".players VALUES('zz-invalid',1,0,100,'NOVICE',0,0,NULL,NULL)");
        try(var source=DriverManager.getConnection(env("GAME_TEST_DB_URL"),env("GAME_TEST_DB_USER"),env("GAME_TEST_DB_PASSWORD"))){source.setSchema(schema);assertThrows(GameFailure.class,()->importer.importFrom(source));}assertEquals(0,scalar("SELECT COUNT(*) FROM game_players WHERE user_id=?",staged));
        consume(event("user.registered",user,Map.of()));consume(event("progress.missed",user,Map.of("scheduledDate",day)));consume(completed(user,quest,1000,20));assertEquals(original,game.stats(user));assertEquals(1,scalar("SELECT COUNT(*) FROM game_rewards WHERE user_id=?",user));
        String next=UUID.randomUUID().toString();reserve(user,next);consume(completed(user,next,100,30));assertEquals(273,game.stats(user).xp());assertEquals(5,game.stats(user).totalPersonalRecords());
        String upgrade="upgrade_"+UUID.randomUUID().toString().replace("-","");Flyway.configure().dataSource(env("GAME_TEST_DB_URL"),env("GAME_TEST_DB_USER"),env("GAME_TEST_DB_PASSWORD")).schemas(upgrade).defaultSchema(upgrade).target("1").load().migrate();jdbc.update("INSERT INTO "+upgrade+".game_players VALUES(?,5,123,40,'ATHLETE',4,3,NULL,NULL,0,?)",user,json.writeValueAsString(Compliance.empty()));Flyway.configure().dataSource(env("GAME_TEST_DB_URL"),env("GAME_TEST_DB_USER"),env("GAME_TEST_DB_PASSWORD")).schemas(upgrade).defaultSchema(upgrade).load().migrate();assertEquals(123,scalar("SELECT xp FROM "+upgrade+".game_players WHERE user_id=?",user));
    }
    @Test @Order(9) void reconciliationSettlesCanonicalEventAndNeverBlindlyExpiresPendingReservation()throws Exception{
        var a=register();String user=id(a),q=UUID.randomUUID().toString();reserve(user,q);jdbc.update("UPDATE game_reservations SET updated_at=? WHERE quest_id=?",Timestamp.from(Instant.now().minusSeconds(600)),q);String path="/internal/training/quests/"+q+"/settlement";
        settlements.put(path,Map.of("userId",user,"questId",q,"status","PENDING","closureFinal",false));app.getBean(ReservationReconciler.class).reconcile();assertEquals("AUTHORIZED",app.getBean(Store.class).reservation(q).orElseThrow().status());
        settlements.put(path,Map.of("userId",user,"questId",q,"status","COMPLETED","closureFinal",true,"completion",completed(user,q,100,20)));app.getBean(ReservationReconciler.class).reconcile();assertEquals(100,game.stats(user).xp());assertEquals("SETTLED",app.getBean(Store.class).reservation(q).orElseThrow().status());app.getBean(ReservationReconciler.class).reconcile();assertEquals(100,game.stats(user).xp());
    }
    @Test @Order(10) void complianceRevisionGapReconcilesBeforeProjectionAndStaleUpdatesAreIgnored()throws Exception{
        var a=register();String user=id(a);var summary=new Compliance(3,4,1,2,2,3,1,1);projections.put("/internal/progress/compliance/"+user,Map.of("userId",user,"revision",5,"compliance",summary));consume(event("progress.compliance",user,Map.of("revision",3,"compliance",Compliance.empty())));assertEquals(5,game.stats(user).complianceRevision());assertEquals(3,game.stats(user).streakDays());consume(event("progress.compliance",user,Map.of("revision",4,"compliance",Compliance.empty())));assertEquals(summary,game.stats(user).compliance());consume(event("progress.compliance",user,Map.of("revision",6,"compliance",Compliance.empty())));assertEquals(6,game.stats(user).complianceRevision());assertEquals(0,game.stats(user).streakDays());
    }
    @Test @Order(11) void databaseOutageFailsClosedAndRecovers()throws Exception{
        var a=register();String pg=env("GAME_TEST_PG_CONTAINER");docker("stop",pg);try{assertEquals(503,call(direct,"GET","/health",null,null,false).statusCode());assertEquals(503,call(edge,"GET","/api/player/stats",token(a),null,false).statusCode());}finally{docker("start",pg);awaitHttp(direct+"/health");awaitHttp(authUrl+"/health");}
    }
    @Test @Order(12) void outboxFailureRollsBackRewardRecordsInboxAndReservation()throws Exception{
        var a=register();String user=id(a),q=UUID.randomUUID().toString();reserve(user,q);jdbc.update("UPDATE game_players SET xp=990 WHERE user_id=?",user);app.getBean(Store.class).record(user,"squat",300);var original=game.stats(user);var e=completed(user,q,10,20);
        jdbc.execute("ALTER TABLE game_outbox ADD CONSTRAINT deny_test_event CHECK (data_json NOT LIKE '%"+user+"%')");
        try{assertThrows(RuntimeException.class,()->consume(e));assertEquals(original,game.stats(user));assertEquals(0,scalar("SELECT COUNT(*) FROM game_rewards WHERE quest_id=?",q));assertEquals(0,scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",e.get("eventId")));assertEquals("AUTHORIZED",app.getBean(Store.class).reservation(q).orElseThrow().status());assertEquals(300,app.getBean(Store.class).records(user).get("squat"));}
        finally{jdbc.execute("ALTER TABLE game_outbox DROP CONSTRAINT deny_test_event");}
        consume(e);assertEquals(2,game.stats(user).level());assertEquals(5,game.stats(user).xp());assertEquals(1,scalar("SELECT COUNT(*) FROM game_rewards WHERE quest_id=?",q));
    }


    int awards(String user,String code){return scalar("SELECT COUNT(*) FROM game_achievements WHERE user_id=? AND code=?",user,code);}
    Map<String,Object> pauseEvent(String user,String pauseId,LocalDate start,LocalDate end,Instant occurredAt){
        var data=new HashMap<String,Object>();data.put("pauseId",pauseId);data.put("start",start.toString());data.put("end",end==null?null:end.toString());data.put("reason","AGENDA");data.put("sessions",List.of());
        var event=event("training.paused",user,data);event.put("occurredAt",occurredAt.toString());return event;
    }
    Map<String,Object> resumeEvent(String user,String pauseId,Instant occurredAt){
        var event=event("training.resumed",user,Map.of("pauseId",pauseId,"resumedOn",occurredAt.atZone(Model.ZONE).toLocalDate().toString(),"sessions",List.of()));event.put("occurredAt",occurredAt.toString());return event;
    }
    @Test @Order(13) void ownedAchievementApiAndFirstRecordUseConfirmedResults()throws Exception{
        var a=register();var b=register();String user=id(a),quest=UUID.randomUUID().toString();
        assertEquals(401,call(edge,"GET","/api/player/achievements",null,null,false).statusCode());
        var initial=call(edge,"GET","/api/player/achievements?userId="+id(b),token(a),null,false);assertEquals(200,initial.statusCode());assertEquals(0,((Number)map(initial).get("unlocked")).intValue());assertTrue(initial.headers().firstValue("Cache-Control").orElse("").contains("no-store"));
        reserve(user,quest);var completion=completed(user,quest,100,10);consume(completion);
        assertEquals(1,awards(user,"FIRST_MISSION"));assertEquals(0,awards(user,"FIRST_RECORD"));
        var saved=game.achievements(user);var retry=new HashMap<>(completion);retry.put("eventId",UUID.randomUUID().toString());consume(retry);consume(completion);assertEquals(saved,game.achievements(user));
        String second=UUID.randomUUID().toString();reserve(user,second);consume(completed(user,second,100,11));assertEquals(1,awards(user,"FIRST_RECORD"));assertEquals(2,game.achievements(user).unlocked());assertEquals(0,game.achievements(id(b)).unlocked());
        assertEquals(0,((Number)map(call(edge,"GET","/api/player/achievements?userId="+user,token(b),null,false)).get("unlocked")).intValue());
        assertTrue(game.achievements(user).achievements().stream().allMatch(x->!x.condition().isBlank() && (!x.unlocked() || x.unlockedAt()!=null && x.unlockedOn()!=null)));
    }
    @Test @Order(14) void streakBoundaryRepeatedAndStaleEventsUnlockOnce()throws Exception{
        var a=register();String user=id(a);long revision=0;
        for(int days:new int[]{6,7,8}) {
            var summary=new Compliance(days,days,0,0,0,0,0,0);
            var e=event("progress.compliance",user,Map.of("revision",++revision,"compliance",summary));consume(e);consume(e);
            assertEquals(days>=7?1:0,awards(user,"CONSISTENCY_7"));
        }
        var original=game.achievements(user);
        consume(event("progress.compliance",user,Map.of("revision",1,"compliance",Compliance.empty())));
        assertEquals(original,game.achievements(user));
        consume(event("progress.compliance",user,Map.of("revision",4,"compliance",new Compliance(0,8,0,0,0,0,0,0))));assertEquals(1,awards(user,"CONSISTENCY_7"));
    }
    @Test @Order(15) void rabbitPauseAndResumeCanArriveAfterCompletionAndInReverseOrder()throws Exception{
        var a=register();String user=id(a),quest=UUID.randomUUID().toString(),pause=UUID.randomUUID().toString();var today=LocalDate.now(Model.ZONE);
        reserve(user,quest);consume(completed(user,quest,100,10));assertEquals(0,awards(user,"COMEBACK"));
        var resumed=resumeEvent(user,pause,today.minusDays(1).atTime(12,0).atZone(Model.ZONE).toInstant());publish(resumed);await(()->scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",resumed.get("eventId"))==1,20);assertEquals(0,awards(user,"COMEBACK"));
        var paused=pauseEvent(user,pause,today.minusDays(2),null,today.minusDays(2).atTime(12,0).atZone(Model.ZONE).toInstant());publish(paused);await(()->awards(user,"COMEBACK")==1,20);
        var before=game.achievements(user);paused.put("eventId",UUID.randomUUID().toString());consume(paused);consume(resumed);assertEquals(before,game.achievements(user));
    }
    @Test @Order(16) void finitePauseEndAndBusinessMidnightAreExactBoundaries()throws Exception{
        var a=register();String user=id(a),pause=UUID.randomUUID().toString();var end=LocalDate.now(Model.ZONE).minusDays(1);
        consume(pauseEvent(user,pause,end,end,end.atTime(8,0).atZone(Model.ZONE).toInstant()));
        Instant boundary=end.plusDays(1).atStartOfDay(Model.ZONE).toInstant();
        for(int n=0;n<2;n++){
            String quest=UUID.randomUUID().toString();reserve(user,quest);var e=completed(user,quest,10,10);var data=new HashMap<String,Object>((Map<String,Object>)e.get("data"));
            Instant time=n==0?boundary.minusSeconds(1):boundary;data.put("scheduledDate",time.atZone(Model.ZONE).toLocalDate().toString());data.put("completedAt",time.toString());e.put("data",data);consume(e);assertEquals(n,awards(user,"COMEBACK"));
        }
    }
    @Test @Order(17) void awardFailureRollsBackRewardPlayerReservationAndInbox()throws Exception{
        var a=register();String user=id(a),quest=UUID.randomUUID().toString();reserve(user,quest);var e=completed(user,quest,100,10);
        Model.uuid(user);
        jdbc.execute("ALTER TABLE game_achievements ADD CONSTRAINT achievements_test_failure CHECK(user_id<>'"+user+"' OR code<>'FIRST_MISSION')");
        try { assertThrows(RuntimeException.class,()->consume(e)); }
        finally { jdbc.execute("ALTER TABLE game_achievements DROP CONSTRAINT achievements_test_failure"); }
        assertEquals(0,scalar("SELECT COUNT(*) FROM game_rewards WHERE quest_id=?",quest));assertEquals(0,scalar("SELECT COUNT(*) FROM game_inbox WHERE event_id=?",e.get("eventId")));assertEquals(0,game.stats(user).xp());assertEquals("AUTHORIZED",app.getBean(Store.class).reservation(quest).orElseThrow().status());assertEquals(0,game.achievements(user).unlocked());
        consume(e);assertEquals(1,game.achievements(user).unlocked());
    }
    @Test @Order(18) void awardsSurviveRestartAndLogoutRevokesAccess()throws Exception{
        var a=register();String user=id(a),quest=UUID.randomUUID().toString();reserve(user,quest);consume(completed(user,quest,100,10));var before=game.achievements(user);
        int port=URI.create(direct).getPort();app.close();startGame(port);assertEquals(before,game.achievements(user));
        assertEquals(200,call(edge,"GET","/api/player/achievements",token(a),null,false).statusCode());assertEquals(204,call(edge,"POST","/api/auth/logout",token(a),null,false).statusCode());assertEquals(401,call(edge,"GET","/api/player/achievements",token(a),null,false).statusCode());
    }
    @Test @Order(19) void pendingRewardSummaryIsOwnedReadOnlyAndTracksSettlement()throws Exception{
        var a=register();var b=register();String user=id(a),quest=UUID.randomUUID().toString();
        assertEquals(401,call(edge,"GET","/api/player/rewards",null,null,false).statusCode());
        reserve(user,quest);
        int before=scalar("SELECT COUNT(*) FROM game_outbox WHERE data_json::jsonb->>'userId'=?",user);
        var pending=call(edge,"GET","/api/player/rewards?userId="+id(b),token(a),null,false);
        assertEquals(200,pending.statusCode());assertEquals(1,((Number)map(pending).get("pendingCount")).intValue());
        assertTrue(pending.headers().firstValue("Cache-Control").orElse("").contains("no-store"));
        assertEquals(before,scalar("SELECT COUNT(*) FROM game_outbox WHERE data_json::jsonb->>'userId'=?",user));
        assertEquals(0,((Number)map(call(edge,"GET","/api/player/rewards?userId="+user,token(b),null,false)).get("pendingCount")).intValue());
        var event=completed(user,quest,100,10);consume(event);consume(event);
        assertEquals(0,((Number)map(call(edge,"GET","/api/player/rewards",token(a),null,false)).get("pendingCount")).intValue());
        assertEquals(100,game.stats(user).xp());
        String released=UUID.randomUUID().toString();reserve(user,released);game.release(user,released);
        assertEquals(0,game.rewards(user).pendingCount());
        assertEquals(204,call(edge,"POST","/api/auth/logout",token(a),null,false).statusCode());
        assertEquals(401,call(direct,"GET","/api/player/rewards",token(a),null,false).statusCode());
    }

}
