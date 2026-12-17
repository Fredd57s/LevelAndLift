package com.level_and_lift.project;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import com.level_and_lift.project.ports.outbound.RoutineQuestRepositoryPort;
import com.level_and_lift.project.core.routine_planner.*;
import java.net.*;
import java.net.http.*;
import java.util.*;
import java.time.*;
import java.util.regex.*;
import static org.junit.jupiter.api.Assertions.*;
@SpringBootTest(webEnvironment=SpringBootTest.WebEnvironment.RANDOM_PORT, properties="profile.migrate-on-start=true")
class ApiIntegrationTest {
    @Test void scheduledSessionsPauseResumeAndRepeatedExerciseSaves()throws Exception {
        String token=field(account(),"token"),other=field(account(),"token");

        var today=LocalDate.now(ZoneId.of("America/Guayaquil"));

        String payload="{\"requestKey\":\"schedule-test\",\"title\":\"Plan\",\"dates\":[\""+today+"\",\""+today.plusDays(2)+"\"],\"exercises\":[{\"name\":\"Squat\",\"sets\":3,\"reps\":10,\"weightKg\":20}]}";

        var created=call("POST","/api/planning/schedule",token,payload);assertEquals(200,created.statusCode(),created.body());

        assertEquals(created.body(),call("POST","/api/planning/schedule",token,payload).body());
        String quest=field(created.body(),"questId"),exercise=field(created.body(),"id");
        assertEquals(400,call("PUT","/api/planning/session",other,"{\"questId\":\""+quest+"\",\"cancel\":true}").statusCode());
        String path="/api/quests/"+quest+"/exercises/"+exercise;

        for(int n=1;n<=3;n++)assertEquals(204,call("PUT",path,token,"{\"sets\":"+n+",\"reps\":10,\"weightKg\":20}").statusCode());

        var list=call("GET","/api/quests",token,null);assertTrue(list.body().contains("\"completedSets\":3"));
        assertEquals(200,call("POST","/api/planning/pause",token,"{\"reason\":\"HEALTH\"}").statusCode());
        assertEquals(409,call("PUT",path,token,"{\"sets\":3,\"reps\":10,\"weightKg\":20}").statusCode());

        var progress=call("GET","/api/progression",token,null);assertTrue(progress.body().contains("\"pausedSessionsThisWeek\":2"),progress.body());
        assertEquals(503,call("POST","/api/progression/recommendation",token,"{\"questId\":\""+quest+"\"}").statusCode());
        assertEquals(200,call("POST","/api/planning/resume",token,null).statusCode());
        assertEquals(204,call("PUT",path,token,"{\"sets\":3,\"reps\":10,\"weightKg\":20}").statusCode());
        assertEquals(200,call("POST","/api/quests/complete",token,"{\"questId\":\""+quest+"\"}").statusCode());
        assertTrue(call("GET","/api/player/stats",token,null).body().contains("\"streakDays\":1"));
    }
    @Test void sportsProfileUsesExistingSessionAndSurvivesNewHttpReads() throws Exception {
        String token = field(account(), "token"), other = field(account(), "token");
        assertEquals(401, call("GET", "/api/athlete/profile", null, null).statusCode());
        var saved = call("PUT", "/api/athlete/profile", token, "{\"version\":0,\"goal\":\"STRENGTH\",\"sharedFields\":[\"goal\"]}");
        assertEquals(200, saved.statusCode(), saved.body());
        assertTrue(call("GET", "/api/athlete/profile", token, null).body().contains("STRENGTH"));
        assertFalse(call("GET", "/api/athlete/profile", other, null).body().contains("STRENGTH"));
        assertEquals(409, call("PUT", "/api/athlete/profile", token, "{\"version\":0}").statusCode());
    }
    @Autowired Environment env;
    @Autowired RoutineQuestRepositoryPort quests;
    final HttpClient http=HttpClient.newHttpClient();
    HttpResponse<String> call(String method,String path,String token,String body)throws Exception {
        var request=HttpRequest.newBuilder(URI.create("http://localhost:"+env.getProperty("local.server.port")+path)).header("Content-Type","application/json");
        if(token!=null)request.header("Authorization","Bearer "+token);
        request.method(method,body==null?HttpRequest.BodyPublishers.noBody():HttpRequest.BodyPublishers.ofString(body));
        return http.send(request.build(),HttpResponse.BodyHandlers.ofString());
    }
    String field(String body,String name){var m=Pattern.compile("\""+name+"\"\s*:\s*\"([^\"]+)\"").matcher(body);assertTrue(m.find(),body);return m.group(1);}
    String account()throws Exception {
        var r=call("POST","/api/auth/register",null,"{\"username\":\"u"+UUID.randomUUID().toString().replace("-","")+"\",\"password\":\"training-password\"}");
        assertEquals(201,r.statusCode(),r.body());return r.body();
    }
    @Test void ownerIsolationPersistenceRewardsAndRevocation()throws Exception {
        assertEquals(401,call("GET","/api/quests",null,null).statusCode());

        String token=field(account(),"token"),other=field(account(),"token");

        var created=call("POST","/api/quests",token,"{\"title\":\"Integration workout\",\"exercises\":[{\"name\":\"Squat\",\"sets\":1,\"reps\":10,\"weightKg\":20}]}");

        assertEquals(201,created.statusCode(),created.body());

        String quest=field(created.body(),"questId"),exercise=field(created.body(),"id");

        assertEquals("[]",call("GET","/api/quests",other,null).body());

        String completion="{\"questId\":\""+quest+"\",\"isPersonalRecord\":true}";

        assertEquals(404,call("POST","/api/quests/complete",other,completion).statusCode());
        assertEquals(400,call("POST","/api/quests/complete",token,completion).statusCode());

        String record="/api/quests/"+quest+"/exercises/"+exercise;

        assertEquals(404,call("PUT",record,other,"{\"sets\":1,\"reps\":10,\"weightKg\":20}").statusCode());
        assertEquals(204,call("PUT",record,token,"{\"sets\":1,\"reps\":10,\"weightKg\":20}").statusCode());
        assertEquals(200,call("POST","/api/quests/complete",token,completion).statusCode());
        assertEquals(400,call("POST","/api/quests/complete",token,completion).statusCode());

        var stats=call("GET","/api/player/stats",token,null);

        assertTrue(stats.body().contains("\"level\":2"),stats.body());
        assertTrue(stats.body().contains("\"xp\":0"),stats.body());
        var loaded=call("GET","/api/quests",token,null);
        assertTrue(loaded.body().contains("COMPLETED"),loaded.body());
        assertTrue(loaded.body().contains("\"completedSets\":1"),loaded.body());
        var inbox=call("GET","/api/notifications",token,null);assertEquals(200,inbox.statusCode());assertTrue(inbox.body().contains("Mision completada"),inbox.body());
        assertEquals(204,call("POST","/api/auth/logout",token,null).statusCode());
        assertEquals(401,call("GET","/api/player/stats",token,null).statusCode());
    }
    @Test void missedPlannedDayIsPenalizedOnceAndRecoveryIsLimited()throws Exception {
        String account=account(),token=field(account,"token"),owner=field(account,"id");
        for(int i=0;i<2;i++){
            var q=new RoutineQuest(UUID.randomUUID().toString(),"Missed workout",List.of(new Exercise("e","Squat",1,10,20)),1000);
            q.setOwnerId(owner);q.setScheduledDate(LocalDate.now(ZoneId.of("America/Guayaquil")).minusDays(1));quests.save(q);
        }
        for(int i=0;i<2;i++)assertTrue(call("GET","/api/player/stats",token,null).body().contains("\"hp\":85"));
        var recovered=call("POST","/api/player/recover",token,null);assertEquals(200,recovered.statusCode(),recovered.body());assertTrue(recovered.body().contains("\"hp\":100"));
        assertEquals(409,call("POST","/api/player/recover",token,null).statusCode());
    }
}
