package com.cloudweather.exception;

import com.cloudweather.dto.ApiError;
import jakarta.validation.ConstraintViolationException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.HandlerMethodValidationException;

/**
 * Turns exceptions into clean JSON errors with the correct HTTP status.
 * Users get friendly messages; internal details stay in the server logs only.
 */
@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    private static final String INVALID_CITY_MESSAGE =
            "City names can only contain letters, spaces, hyphens, apostrophes, and periods (max 85 characters).";

    /** 404: the city doesn't exist. */
    @ExceptionHandler(CityNotFoundException.class)
    public ResponseEntity<ApiError> handleCityNotFound(CityNotFoundException ex) {
        return build(HttpStatus.NOT_FOUND, "We couldn't find that city. Check the spelling and try again.");
    }

    /** 400: the city parameter failed validation (@NotBlank, @Size, @Pattern). */
    @ExceptionHandler({HandlerMethodValidationException.class, ConstraintViolationException.class})
    public ResponseEntity<ApiError> handleInvalidInput(Exception ex) {
        return build(HttpStatus.BAD_REQUEST, INVALID_CITY_MESSAGE);
    }

    /** 400: the city parameter is missing entirely. */
    @ExceptionHandler(MissingServletRequestParameterException.class)
    public ResponseEntity<ApiError> handleMissingParam(MissingServletRequestParameterException ex) {
        return build(HttpStatus.BAD_REQUEST, "Please provide a city name.");
    }

    /** 503: an external weather provider failed. (The client already logged the safe details.) */
    @ExceptionHandler(WeatherProviderException.class)
    public ResponseEntity<ApiError> handleProviderFailure(WeatherProviderException ex) {
        return build(HttpStatus.SERVICE_UNAVAILABLE,
                "Weather data is temporarily unavailable. Please try again in a moment.");
    }

    /** Everything else. */
    @ExceptionHandler(Exception.class)
    public ResponseEntity<ApiError> handleEverythingElse(Exception ex) {
        // Spring's own web errors (unknown URL = 404, wrong HTTP method = 405, ...) carry their own status.
        if (ex instanceof ErrorResponse springError) {
            HttpStatusCode code = springError.getStatusCode();
            HttpStatus status = HttpStatus.resolve(code.value());
            String reason = status != null ? status.getReasonPhrase() : "Error";
            String message = code.value() == 404 ? "Not found." : "The request could not be processed.";
            return ResponseEntity.status(code).body(new ApiError(code.value(), reason, message));
        }

        // A genuine bug: log full details on the server, show a generic message to the user.
        log.error("Unexpected error while handling request", ex);
        return build(HttpStatus.INTERNAL_SERVER_ERROR, "An unexpected error occurred. Please try again.");
    }

    private ResponseEntity<ApiError> build(HttpStatus status, String message) {
        return ResponseEntity.status(status).body(new ApiError(status.value(), status.getReasonPhrase(), message));
    }
}