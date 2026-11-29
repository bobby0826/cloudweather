package com.cloudweather.dto;

import java.util.List;

public record WeatherResponse(
        String city,
        String country,
        String units,
        CurrentWeather current,
        AirQuality airQuality,
        List<DailyForecast> forecast
) {}