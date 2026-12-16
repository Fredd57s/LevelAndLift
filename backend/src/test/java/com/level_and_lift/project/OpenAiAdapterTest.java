package com.level_and_lift.project;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import com.level_and_lift.project.adapters.ai.OpenAiRecommendationAdapter;
import org.springframework.web.reactive.function.client.WebClient;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.util.concurrent.atomic.AtomicReference;
class OpenAiAdapterTest {
 @Test void responsesContractParsesTextAfterReasoningAndKeepsKeyServerSide()throws Exception {
  var server=HttpServer.create(new InetSocketAddress("127.0.0.1",0),0);var request=new AtomicReference<String>();var authorization=new AtomicReference<String>();
  server.createContext("/v1/responses",exchange -> {
   request.set(new String(exchange.getRequestBody().readAllBytes(),java.nio.charset.StandardCharsets.UTF_8));authorization.set(exchange.getRequestHeaders().getFirst("Authorization"));
   byte[] bytes="{\"status\":\"completed\",\"output\":[{\"type\":\"reasoning\"},{\"type\":\"message\",\"content\":[{\"type\":\"output_text\",\"text\":\"Variacion de prueba\"}]}]}".getBytes(java.nio.charset.StandardCharsets.UTF_8);
   exchange.getResponseHeaders().add("Content-Type","application/json");exchange.sendResponseHeaders(200,bytes.length);exchange.getResponseBody().write(bytes);exchange.close();
  });server.start();
  try{
   var adapter=new OpenAiRecommendationAdapter(WebClient.builder(),true,"http://127.0.0.1:"+server.getAddress().getPort(),"test-model","local-test-key");
   assertEquals("Variacion de prueba",adapter.requestWorkoutVariation("private-user","squat"));
   assertEquals("Bearer local-test-key",authorization.get());assertTrue(request.get().contains("\"store\":false"));
   assertFalse(request.get().contains("private-user"));assertFalse(request.get().contains("local-test-key"));
   var disabled=new OpenAiRecommendationAdapter(WebClient.builder(),false,"https://api.openai.com","","");assertThrows(IllegalStateException.class,() -> disabled.requestWorkoutVariation("u","squat"));
  }finally{server.stop(0);}
 }
}
