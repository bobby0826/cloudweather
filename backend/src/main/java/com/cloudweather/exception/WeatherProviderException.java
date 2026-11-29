package com.cloudweather.exception;

/** Thrown when an external weather provider fails, times out, or returns bad data. */
public class WeatherProviderException extends RuntimeException {
    public WeatherProviderException(String message) {
        super(message);
    }
}
