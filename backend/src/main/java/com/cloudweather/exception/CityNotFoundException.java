package com.cloudweather.exception;

/** Thrown when the geocoding API finds no city matching the user's search. */
public class CityNotFoundException extends RuntimeException {
    public CityNotFoundException(String city) {
        super("City not found: " + city);
    }
}