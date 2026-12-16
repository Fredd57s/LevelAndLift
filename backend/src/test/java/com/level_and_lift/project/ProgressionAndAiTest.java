package com.level_and_lift.project;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import com.level_and_lift.project.core.progression.*;
import com.level_and_lift.project.core.routine_planner.*;
import com.level_and_lift.project.adapters.ai.AiRecommendationAdapter;
import org.springframework.web.reactive.function.client.WebClient;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.time.*;
import java.util.*;
import java.util.concurrent.atomic.AtomicReference;
class ProgressionAndAiTest {
 @Test void onlyThreeCompleteComparableWeeksCount(){
  Clock c=Clock.fixed(Instant.parse("2026-11-01T15:00:00Z"),ZoneId.of("America/Guayaquil"));
  var history=new ArrayList<RoutineQuest>();
  for(int i=1;i<=3;i++){
   var e=new Exercise("e"+i,"Squat",3,10,20);e.registerExecution(3,10,20);
   var q=new RoutineQuest("q"+i,"Week",List.of(e),1000);q.setStatus(RoutineStatus.COMPLETED);q.setCompletedAt(Instant.parse("2026-10-26T15:00:00Z").minus(Duration.ofDays(7L*i)));history.add(q);
  }
  assertEquals(List.of("squat"),new WeeklyStagnation().detect(history,c));
  history.removeFirst();assertTrue(new WeeklyStagnation().detect(history,c).isEmpty());
  assertFalse(new StagnationDetector().isStagnated(0,0,0));
  assertFalse(new StagnationDetector().isStagnated(Double.NaN,100,100));
 }
 @Test void ollamaContractAndUnavailableConfiguration()throws Exception {
  var server=HttpServer.create(new InetSocketAddress("127.0.0.1",0),0);var request=new AtomicReference<String>();
  server.createContext("/api/generate",exchange -> {
   request.set(new String(exchange.getRequestBody().readAllBytes(),java.nio.charset.StandardCharsets.UTF_8));
   byte[] bytes="{\"response\":\"Variacion de prueba\"}".getBytes(java.nio.charset.StandardCharsets.UTF_8);
   exchange.getResponseHeaders().add("Content-Type","application/json");exchange.sendResponseHeaders(200,bytes.length);exchange.getResponseBody().write(bytes);exchange.close();
  });server.start();
  try{
   var adapter=new AiRecommendationAdapter(WebClient.builder(),true,"http://127.0.0.1:"+server.getAddress().getPort(),"test-model");
   assertEquals("Variacion de prueba",adapter.requestWorkoutVariation("u","squat"));assertTrue(request.get().contains("test-model"));assertTrue(request.get().contains("\"stream\":false"));
   var disabled=new AiRecommendationAdapter(WebClient.builder(),false,"http://127.0.0.1","");assertThrows(IllegalStateException.class,() -> disabled.requestWorkoutVariation("u","squat"));
  }finally{server.stop(0);}
 }
}
