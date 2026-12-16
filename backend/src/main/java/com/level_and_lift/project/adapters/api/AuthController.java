package com.level_and_lift.project.adapters.api;
import com.level_and_lift.project.adapters.persistence.*;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.transaction.annotation.Transactional;
import jakarta.servlet.http.HttpServletRequest;
import java.util.*;
@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final SpringDataAuthUserRepository users;
    private final SpringDataPlayerRepository players;
    private final SessionTokens tokens;
    public AuthController(SpringDataAuthUserRepository users,SpringDataPlayerRepository players,SessionTokens tokens){this.users=users;this.players=players;this.tokens=tokens;}
    public record Credentials(String username,String password) {}
    private boolean valid(Credentials c){return c.username()!=null && c.username().trim().matches("[A-Za-z0-9_.-]{3,40}") && c.password()!=null && c.password().length()>=8 && c.password().length()<=128;}
    private Map<String,String> session(AuthUserJpaEntity u){return Map.of("id",u.getId(),"username",u.getUsername(),"token",tokens.issue(u.getId()));}
    @PostMapping("/register") @Transactional
    public ResponseEntity<?> register(@RequestBody Credentials c) {
        if(!valid(c))return ResponseEntity.badRequest().body(Map.of("message","Usuario: 3-40 letras, numeros o ._-; clave: 8-128 caracteres"));
        String name=c.username().trim();
        if(users.findByUsername(name).isPresent())return ResponseEntity.status(409).body(Map.of("message","Usuario no disponible"));
        var u=new AuthUserJpaEntity(UUID.randomUUID().toString(),name,PasswordHash.encode(c.password()));
        users.saveAndFlush(u);players.save(new PlayerJpaEntity(u.getId(),1,0,100));
        return ResponseEntity.status(201).body(session(u));
    }
    @PostMapping("/login")
    public ResponseEntity<?> login(@RequestBody Credentials c) {
        if(c.username()==null || c.password()==null || c.password().length()>128)return ResponseEntity.status(401).body(Map.of("message","Credenciales incorrectas"));
        var u=users.findByUsername(c.username().trim());
        if(u.isEmpty() || !PasswordHash.matches(c.password(),u.get().getPassword()))return ResponseEntity.status(401).body(Map.of("message","Credenciales incorrectas"));
        return ResponseEntity.ok(session(u.get()));
    }
    @PostMapping("/logout")
    public ResponseEntity<?> logout(HttpServletRequest r){tokens.revoke(r.getHeader("Authorization").substring(7));return ResponseEntity.noContent().build();}
}
