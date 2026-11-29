package com.cloudweather.dto;

public record CurrentWeather(
        double temperature,
        double feelsLike,
        double high,
        double low,
        String description,
        String icon,
        int humidity,
        double windSpeed,
        double uvIndex,
        double visibility,
        int pressure
) {}
