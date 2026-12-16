package com.level_and_lift.project.adapters.api;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.*;
import org.springframework.web.servlet.HandlerInterceptor;
import jakarta.servlet.http.*;
@Configuration
public class ApiSecurityConfig implements WebMvcConfigurer {
    private final SessionTokens tokens;
    public ApiSecurityConfig(SessionTokens tokens){this.tokens=tokens;}
    @org.springframework.beans.factory.annotation.Value("${app.cors.allowed-origin-patterns:http://localhost:*,http://127.0.0.1:*}")
    private String allowedOrigins;
    public void addCorsMappings(CorsRegistry registry) {
        registry.addMapping("/api/**").allowedOriginPatterns(allowedOrigins.split(",")).allowedMethods("GET","POST","PUT","OPTIONS").allowedHeaders("Content-Type","Authorization");
    }
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new AuthRateLimit()).addPathPatterns("/api/auth/login","/api/auth/register","/api/progression/recommendation");
        registry.addInterceptor(new HandlerInterceptor(){
            public boolean preHandle(HttpServletRequest request,HttpServletResponse response,Object handler)throws Exception {
                if("OPTIONS".equals(request.getMethod())) return true;
                String header=request.getHeader("Authorization");
                String user=header!=null && header.startsWith("Bearer ") ? tokens.resolve(header.substring(7)) : null;
                if(user==null){response.setStatus(401);response.setContentType("application/json");response.getWriter().write("{\"message\":\"Sesion requerida o expirada\"}");return false;}
                request.setAttribute("userId",user);return true;
            }
        }).addPathPatterns("/api/**").excludePathPatterns("/api/auth/login","/api/auth/register");
    }
}
