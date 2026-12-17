package com.level_and_lift.training.adapters.api;

import jakarta.servlet.http.*;
import org.springframework.web.servlet.*;
import org.springframework.web.servlet.config.annotation.*;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.*;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.client.RestClientException;
import org.springframework.dao.DataAccessException;
import org.springframework.transaction.TransactionException;
import java.util.*;
import java.time.DateTimeException;

@Configuration
@RestControllerAdvice
public class ApiConfig implements WebMvcConfigurer {
    private final InternalClient client;
    public ApiConfig(InternalClient client) {this.client=client;}

    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new HandlerInterceptor() {
            public boolean preHandle(HttpServletRequest req,HttpServletResponse res,Object handler) {
                if (Collections.list(req.getHeaders("Authorization")).size() != 1) throw new InternalClient.SessionRequired();
                req.setAttribute("userId",client.validate(req.getHeader("Authorization")));
                return true;
            }
        }).addPathPatterns("/api/**");
    }

    private ResponseEntity<?> error(int code,String message) {
        return ResponseEntity.status(code).body(Map.of("message",message));
    }
    @ExceptionHandler(InternalClient.SessionRequired.class)
    ResponseEntity<?> unauthorized() {return error(401,"Sesión requerida o expirada");}
    @ExceptionHandler({RestClientException.class,DataAccessException.class,TransactionException.class})
    ResponseEntity<?> unavailable() {return error(503,"Servicio temporalmente indisponible");}
    @ExceptionHandler(NoSuchElementException.class)
    ResponseEntity<?> missing(NoSuchElementException e) {return error(404,e.getMessage());}
    @ExceptionHandler(IllegalStateException.class)
    ResponseEntity<?> conflict(IllegalStateException e) {return error(409,e.getMessage());}
    @ExceptionHandler({IllegalArgumentException.class,HttpMessageNotReadableException.class,DateTimeException.class})
    ResponseEntity<?> invalid() {return error(400,"Revisa las fechas, los ejercicios y los datos enviados");}
}
