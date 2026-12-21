package com.level_and_lift.training;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.*;
import tools.jackson.databind.*;
import java.net.*;
import java.net.http.*;
import java.time.*;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment=SpringBootTest.WebEnvironment.RANDOM_PORT,properties={
    "spring.datasource.url=jdbc:h2:mem:training;MODE=PostgreSQL;DB_CLOSE_DELAY=-1",
    "spring.datasource.username=sa","spring.datasource.password=","spring.flyway.enabled=true",
    "training.outbox.enabled=false"})
class TrainingTest {
    @LocalServerPort int port;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;
    @Autowired Clock clock;
    static HttpServer stub;
    static volatile int rewardCode;
    static int reservations,releases;
    static final HttpClient http=HttpClient.newHttpClient();
    final String exercise="{\"name\":\"Press\",\"sets\":2,\"reps\":8,\"weightKg\":10}";
    LocalDate today;

    @DynamicPropertySource
    static void endpoints(DynamicPropertyRegistry registry) throws Exception {
        stub=HttpServer.create(new InetSocketAddress("127.0.0.1",0),0);
        stub.createContext("/internal/auth/validate",x->{
            String token=x.getRequestHeaders().getFirst("Authorization");
            String user="Bearer alice".equals(token)?"alice":"bob";
            byte[] body=("{\"userId\":\""+user+"\",\"username\":\"demo\"}").getBytes();
            x.getResponseHeaders().set("Content-Type","application/json");
            x.sendResponseHeaders("Bearer invalid".equals(token)?401:200,body.length);
            x.getResponseBody().write(body);
            x.close();
        });
        stub.createContext("/internal/gamification/reservations/",x->{
            if(!"integration-test".equals(x.getRequestHeaders().getFirst("X-Service-Token"))) {
                x.sendResponseHeaders(401,-1);
            } else if(x.getRequestMethod().equals("DELETE")) {
                releases++;
                x.sendResponseHeaders(204,-1);
            } else {
                reservations++;
                String body=new String(x.getRequestBody().readAllBytes(),java.nio.charset.StandardCharsets.UTF_8);
                x.sendResponseHeaders(body.contains("\"userId\":\"alice\"")?rewardCode:400,-1);
            }
            x.close();
        });
        stub.start();
        for(String key:List.of("AUTH_URL","GAMIFICATION_URL"))
            registry.add(key,()->"http://127.0.0.1:"+stub.getAddress().getPort());
        registry.add("TRAINING_INTERNAL_TOKEN",()->"integration-test");
    }

    @AfterAll static void stop(){if(stub!=null) stub.stop(0);}

    @BeforeEach void reset() {
        today=LocalDate.now(clock);
        rewardCode=200;
        reservations=releases=0;
        for(String t:List.of("quest_exercises","routine_quests","training_plans","training_pauses","training_outbox","routine_templates"))
            db.update("delete from "+t);
    }

    JsonNode call(int expected,String method,String path,String body,String token) throws Exception {
        var req=HttpRequest.newBuilder(URI.create("http://127.0.0.1:"+port+path))
            .timeout(Duration.ofSeconds(15)).header("Authorization","Bearer "+token)
            .header("X-User-Id","alice").header("Content-Type","application/json")
            .method(method,HttpRequest.BodyPublishers.ofString(body)).build();
        var result=http.send(req,HttpResponse.BodyHandlers.ofString());
        assertEquals(expected,result.statusCode(),path+" "+result.body());
        return result.body().isEmpty()?null:json.readTree(result.body());
    }

    JsonNode create(int count,LocalDate day,int code) throws Exception {
        return call(code,"POST","/api/quests","{\"title\":\"Test\",\"scheduledDate\":\""+day+
            "\",\"exercises\":["+String.join(",",Collections.nCopies(count,exercise))+"]}","alice");
    }

    void record(JsonNode q,int i,String token,int code) throws Exception {
        call(code,"PUT","/api/quests/"+q.get("questId").asString()+"/exercises/"+
            q.get("exercises").get(i).get("id").asString(),"{\"sets\":2,\"reps\":8,\"weightKg\":10}",token);
    }

    void close(JsonNode q,int code) throws Exception {
        call(code,"POST","/api/quests/complete","{\"questId\":"+q.get("questId")+
            ",\"userId\":\"bob\",\"isPersonalRecord\":true}","alice");
    }

    @Test void ownershipAndDates() throws Exception {
        call(200,"GET","/health","","invalid");
        call(401,"GET","/api/quests","","invalid");
        create(1,today.minusDays(1),400);
        create(1,today.plusYears(1).plusDays(1),400);
        var future=create(1,today.plusYears(1),201);
        record(future,0,"alice",409);
        close(future,409);
        var q=create(1,today,201);
        record(q,0,"bob",404);
        assertEquals(0,call(200,"GET","/api/quests","","bob").size());
        assertEquals(2,call(200,"GET","/api/quests","","alice").size());
    }

    @Test void thresholdAndRewards() throws Exception {
        var q=create(5,today,201);
        for(int i=0;i<3;i++) record(q,i,"alice",204);
        close(q,409);
        assertEquals(0,reservations);
        record(q,3,"alice",204);
        rewardCode=409;
        close(q,409);
        rewardCode=503;
        close(q,503);
        rewardCode=200;
        close(q,200);
        close(q,409);
        record(q,4,"alice",409);
        var event=json.readTree(db.queryForObject("select payload from training_outbox where event_type='training.completed'",String.class));
        assertEquals("alice",event.at("/data/userId").asString());
        assertFalse(event.at("/data/isPersonalRecord").asBoolean());
        assertEquals(0.8,event.at("/data/completionRate").asDouble());
    }

    @Test void pauseWindow() throws Exception {
        String body="{\"title\":\"Test\",\"requestKey\":\"days\",\"exercises\":["+exercise+
            "],\"start\":\""+today+"\",\"end\":\""+today.plusDays(99)+"\",\"weekdays\":[1,2,3,4,5,6,7]}";
        var sessions=call(200,"POST","/api/planning/schedule",body,"alice");
        assertEquals(100,sessions.size());
        record(sessions.get(0),0,"alice",204);
        call(200,"POST","/api/planning/schedule",body,"bob");
        long start=System.nanoTime();
        call(200,"POST","/api/planning/pause","{\"reason\":\"AGENDA\",\"end\":\""+today.plusDays(59)+"\"}","alice");
        System.out.println("PAUSE 60/200: "+(System.nanoTime()-start)/1000000+" ms");
        assertEquals(60,db.queryForObject("select count(*) from routine_quests where status='PAUSED'",Integer.class));
        record(sessions.get(0),0,"alice",409);
        call(200,"POST","/api/planning/resume","","alice");
        assertEquals("IN_PROGRESS",db.queryForObject("select status from routine_quests where id=?",String.class,sessions.get(0).get("questId").asString()));
        assertEquals(0,db.queryForObject("select count(*) from routine_quests where status='PAUSED'",Integer.class));
    }

    @Test void copyEditCancelAndRetry() throws Exception {
        String body="{\"requestKey\":\"a\",\"title\":\"Test\",\"dates\":[\""+today+"\"],\"exercises\":["+exercise+"]}";
        String path="/api/planning/";
        var original=call(200,"POST",path+"schedule",body,"alice");
        assertEquals(original,call(200,"POST",path+"schedule",body,"alice"));
        call(409,"POST",path+"schedule",body.replace("Test","Other"),"alice");
        String copy="{\"requestKey\":\"b\",\"sourceWeek\":\""+today+"\",\"weeks\":2}";
        var weeks=call(200,"POST",path+"copy-week",copy,"alice");
        assertEquals(2,weeks.size());
        assertEquals(weeks,call(200,"POST",path+"copy-week",copy,"alice"));
        String edit="{\"questId\":"+weeks.get(0).get("questId")+",\"futureSeries\":true,";
        call(404,"PUT",path+"session",edit+"\"cancel\":true}","bob");
        assertEquals(2,call(200,"PUT",path+"session",edit+"\"title\":\"New\"}","alice").size());
        assertEquals(2,call(200,"PUT",path+"session",edit+"\"cancel\":true}","alice").size());
    }

    @Test void rollbackReleasesReservation() throws Exception {
        var q=create(1,today,201);
        record(q,0,"alice",204);
        db.execute("alter table training_outbox add constraint simulate_failure check(event_type<>'training.completed')");
        try {
            close(q,503);
            assertEquals(1,releases);
            assertEquals("IN_PROGRESS",db.queryForObject("select status from routine_quests",String.class));
        } finally {
            db.execute("alter table training_outbox drop constraint simulate_failure");
        }
        close(q,200);
    }

    @Test void importedHistoryAndIndefinitePause() throws Exception {
        db.update("""
            insert into routine_quests(id,owner_id,name,base_xp,status,scheduled_date,completed_at)
            values ('old','alice','Legacy',1000,'COMPLETED',?,current_timestamp)
            """,today.minusDays(1));
        db.update("""
            insert into quest_exercises(quest_id,exercise_order,exercise_id,exercise_name,target_sets,target_reps,
                target_weight_kg,completed_sets,completed_reps,completed_weight_kg)
            values ('old',0,'legacy-ex','Press',2,8,10,2,8,10)
            """);
        call(200,"POST","/api/planning/pause","{\"end\":null,\"reason\":\"HEALTH\"}","alice");
        var future=create(1,today.plusDays(10),201);
        assertEquals("PAUSED",future.get("status").asString());
        call(200,"POST","/api/planning/resume","","alice");
        var rows=call(200,"GET","/api/quests","","alice");
        assertEquals("old",rows.at("/0/questId").asString());
        assertEquals("legacy-ex",rows.at("/0/exercises/0/id").asString());
        assertTrue(rows.at("/0/exercises/0/catalogId").isNull());
        assertEquals(10,rows.at("/0/exercises/0/completedWeightKg").asInt());
        assertEquals("COMPLETED",rows.at("/0/status").asString());
        assertEquals("PENDING",rows.at("/1/status").asString());
    }

    @Test void catalogSearchAndPlanningKeepSeparateStableAndExecutionIds() throws Exception {
        String url = "/api/exercises?q=biceps&muscleGroup=ARMS&equipment=DUMBBELLS&type=STRENGTH";
        call(401, "GET", url, "", "invalid");
        var options = call(200, "GET", url, "", "alice");
        assertEquals(1, options.size());
        assertEquals("Curl de bíceps", options.at("/0/name").asString());
        var target = Map.of("catalogId", options.at("/0/id").asString(), "sets", 2, "reps", 8, "weightKg", 10);
        var plan = json.writeValueAsString(Map.of("requestKey", "catalog", "title", "Brazos",
            "dates", List.of(today, today.plusDays(1)), "exercises", List.of(target)));
        var sessions = call(200, "POST", "/api/planning/schedule", plan, "alice");
        assertEquals(sessions, call(200, "POST", "/api/planning/schedule", plan, "alice"));
        assertEquals(target.get("catalogId"), sessions.at("/0/exercises/0/catalogId").asString());
        var plannedEvent = json.readTree(db.queryForObject("select payload from training_outbox where event_type='training.scheduled' order by occurred_at limit 1", String.class));
        assertEquals(target.get("catalogId"), plannedEvent.at("/data/exercises/0/catalogId").asString());
        assertEquals(0, plannedEvent.at("/data/exercises/0/sets").asInt());
        assertEquals(2, plannedEvent.at("/data/exercises/0/targetSets").asInt());

        assertEquals(target.get("catalogId"), sessions.at("/1/exercises/0/catalogId").asString());
        assertNotEquals(sessions.at("/0/exercises/0/id"), sessions.at("/1/exercises/0/id"));
        assertEquals("Curl de bíceps", sessions.at("/0/exercises/0/name").asString());
        var copy = json.writeValueAsString(Map.of("requestKey", "catalog-copy", "sourceWeek", today, "weeks", 1));
        assertEquals(target.get("catalogId"), call(200, "POST", "/api/planning/copy-week", copy, "alice")
            .at("/0/exercises/0/catalogId").asString());
        record(sessions.get(0), 0, "alice", 204);
        close(sessions.get(0), 200);
        var event = json.readTree(db.queryForObject(
            "select payload from training_outbox where event_type='training.completed'", String.class));
        assertEquals(target.get("catalogId"), event.at("/data/exercises/0/catalogId").asString());
    }

    @Test void personalExercisesAreReusableAndPrivate() throws Exception {
        String first = "{\"title\":\"Prueba\",\"exercises\":[" + exercise.replace("Press", "Curl propio T06") + "]}";
        var original = call(201, "POST", "/api/quests", first, "alice");
        String id = original.at("/exercises/0/catalogId").asString();
        var again = call(201, "POST", "/api/quests", first.replace("Curl propio T06", "CURL PROPIO T06"), "alice");
        assertEquals(id, again.at("/exercises/0/catalogId").asString());
        String url = "/api/exercises?q=propio+t06";
        assertTrue(call(200, "GET", url, "", "alice").at("/0/custom").asBoolean());
        assertEquals(0, call(200, "GET", url, "", "bob").size());
        assertEquals(0, call(200, "GET", url + "&publicOnly=true", "", "alice").size());
        String selected = first.replace("\"name\":\"Curl propio T06\"", "\"catalogId\":\"" + id + "\"");
        call(404, "POST", "/api/quests", selected, "bob");
    }

    @Test void templatesArePrivateAndCopyOnlyTargets() throws Exception {
        var quest = create(1, today, 201);
        record(quest, 0, "alice", 204);
        String id = quest.get("questId").asString();
        String create = json.writeValueAsString(Map.of("sourceQuestId", id, "title", "Mi plantilla"));
        String path = "/api/routine-templates";
        call(404, "POST", path, create, "bob");
        var draft = call(201, "POST", path, create, "alice");
        String item = path + "/" + draft.get("id").asString();
        assertEquals(1, call(200, "GET", path, "", "alice").size());
        assertEquals(0, call(200, "GET", path, "", "bob").size());
        call(404, "GET", item, "", "bob");
        call(404, "PUT", item, "{\"version\":1}", "bob");
        call(404, "POST", item + "/schedule", "{\"version\":1,\"requestKey\":\"private\"}", "bob");
        assertEquals(draft, call(200, "GET", item, "", "alice"));
        assertEquals(2, draft.at("/exercises/0/sets").asInt());
        assertEquals(quest.at("/exercises/0/catalogId"), draft.at("/exercises/0/catalogId"));
        assertTrue(draft.at("/exercises/0/completedSets").isMissingNode());
    }

    @Test void templateSchedulesValidateDatesKeepSnapshotsAndRetryAfterEditing() throws Exception {
        var draft = call(201, "POST", "/api/routine-templates",
            "{\"title\":\"Original\",\"exercises\":[" + exercise + "]}", "alice");
        var item = "/api/routine-templates/" + draft.get("id").asString();
        var url = item + "/schedule";
        var before = json.writeValueAsString(Map.of("requestKey", "from-template", "version", 1,
            "dates", List.of(today, today.plusDays(2))));
        call(400, "POST", url, before.replace(today.toString(), today.minusDays(1).toString()), "alice");
        var planned = call(200, "POST", url, before, "alice");
        assertEquals(2, planned.size());
        assertNotEquals(planned.at("/0/exercises/0/id"), planned.at("/1/exercises/0/id"));
        assertEquals(0, planned.at("/0/exercises/0/completedSets").asInt());
        String update = "{\"version\":1,\"title\":\"Actualizada\",\"exercises\":[" +
            exercise.replace("\"sets\":2", "\"sets\":4") + "]}";
        assertEquals(2, call(200, "PUT", item, update, "alice").get("version").asInt());
        call(409, "PUT", item, update, "alice");
        assertEquals(planned, call(200, "POST", url, before, "alice"));
        call(409, "POST", url, before.replace(today.toString(), today.plusDays(1).toString()), "alice");
        call(409, "POST", url, before.replace("from-template", "stale-template"), "alice");
        String next = json.writeValueAsString(Map.of("requestKey", "new-version", "version", 2,
            "dates", List.of(today.plusDays(1))));
        assertEquals(4, call(200, "POST", url, next, "alice").at("/0/exercises/0/targetSets").asInt());
        var rows = call(200, "GET", "/api/quests", "", "alice");
        assertEquals(3, rows.size());
        assertEquals("Original", rows.at("/0/title").asString());
        assertEquals(2, rows.at("/0/exercises/0/targetSets").asInt());
        assertEquals("Actualizada", rows.at("/1/title").asString());
    }
}
