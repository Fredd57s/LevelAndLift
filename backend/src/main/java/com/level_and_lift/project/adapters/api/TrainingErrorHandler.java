package com.level_and_lift.project.adapters.api;

import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import org.springframework.dao.DataAccessException;
import org.springframework.transaction.TransactionException;
import java.util.Map;

@RestControllerAdvice(assignableTypes={PlanningController.class,ProgressionController.class,ExerciseExecutionController.class})
public class TrainingErrorHandler {
    @ExceptionHandler(com.level_and_lift.project.core.application.ProgressionService.Unavailable.class)
    public ResponseEntity<?> ai(com.level_and_lift.project.core.application.ProgressionService.Unavailable e){return ResponseEntity.status(503).body(Map.of("message",e.getMessage()));}
    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<?> invalid(IllegalArgumentException e){return ResponseEntity.badRequest().body(Map.of("message",e.getMessage()));}
    @ExceptionHandler(IllegalStateException.class)
    public ResponseEntity<?> conflict(IllegalStateException e){return ResponseEntity.status(409).body(Map.of("message",e.getMessage()));}
    @ExceptionHandler({DataAccessException.class,TransactionException.class})
    public ResponseEntity<?> database(RuntimeException e){return ResponseEntity.status(503).body(Map.of("message","No se pudo confirmar el guardado. Actualiza la sesión antes de reintentar."));}
}
