package com.level_and_lift.auth.adapters.api;
import com.level_and_lift.auth.core.AuthFailure;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.*;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.dao.DataAccessException;
import java.util.Map;
@RestControllerAdvice
public class ApiErrors {
    @ExceptionHandler(AuthFailure.class) public ResponseEntity<?> auth(AuthFailure failure) {
        return switch (failure.kind()) {
            case INVALID_INPUT -> error(400,"Usuario: 3-40 letras, numeros o ._-; clave: 8-128 caracteres");
            case DUPLICATE_NAME -> error(409,"Usuario no disponible");
            case BAD_CREDENTIALS -> error(401,"Credenciales incorrectas");
            case INVALID_SESSION -> error(401,"Sesión requerida o expirada");
        };
    }
    @ExceptionHandler(HttpMessageNotReadableException.class) public ResponseEntity<?> malformed() { return error(400,"Solicitud JSON invalida"); }
    @ExceptionHandler({DataAccessException.class, org.springframework.transaction.TransactionException.class}) public ResponseEntity<?> unavailable() { return error(503,"Autenticacion temporalmente no disponible"); }
    private ResponseEntity<?> error(int code,String text) { return ResponseEntity.status(code).contentType(MediaType.APPLICATION_JSON).body(Map.of("message",text)); }
}
