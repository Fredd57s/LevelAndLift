package com.level_and_lift.game.adapters.api;
import com.level_and_lift.game.core.GameFailure;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.*;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.dao.DataAccessException;
import org.springframework.transaction.TransactionException;
import java.util.Map;
@RestControllerAdvice
public class Errors {
    @ExceptionHandler(GameFailure.class) public ResponseEntity<?> game(GameFailure e){return error(e.status(),e.getMessage());}
    @ExceptionHandler({HttpMessageNotReadableException.class,MethodArgumentTypeMismatchException.class,MissingServletRequestParameterException.class}) public ResponseEntity<?> invalid(){return error(400,"Solicitud inválida");}
    @ExceptionHandler({DataAccessException.class,TransactionException.class}) public ResponseEntity<?> unavailable(){return error(503,"Gamificación temporalmente no disponible");}
    private ResponseEntity<?> error(int status,String message){return ResponseEntity.status(status).body(Map.of("message",message));}
}
