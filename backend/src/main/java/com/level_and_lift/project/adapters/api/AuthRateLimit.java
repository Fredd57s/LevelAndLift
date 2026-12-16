package com.level_and_lift.project.adapters.api;
import org.springframework.web.servlet.HandlerInterceptor;
import jakarta.servlet.http.*;
import java.time.Instant;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
public class AuthRateLimit implements HandlerInterceptor {
    private record Bucket(Instant start,AtomicInteger count){}
    private final ConcurrentHashMap<String,Bucket> buckets=new ConcurrentHashMap<>();
    public boolean preHandle(HttpServletRequest request,HttpServletResponse response,Object handler)throws Exception {
        if(!"POST".equals(request.getMethod()))return true;
        var now=Instant.now();String key=request.getRemoteAddr()+request.getRequestURI();
        if(buckets.size()>10000){buckets.entrySet().removeIf(e -> e.getValue().start().plusSeconds(900).isBefore(now));if(buckets.size()>10000){response.setStatus(503);return false;}}
        var bucket=buckets.compute(key,(k,old) -> old==null || !old.start().plusSeconds(900).isAfter(now) ? new Bucket(now,new AtomicInteger()) : old);
        int max=request.getRequestURI().endsWith("register")?10:30;
        if(bucket.count().incrementAndGet()<=max)return true;
        response.setStatus(429);response.setHeader("Retry-After","900");response.setContentType("application/json");response.getWriter().write("{\"message\":\"Demasiados intentos. Intenta mas tarde.\"}");return false;
    }
}
