package com.cloudweather.controller;

import com.cloudweather.dto.AirQuality;
import com.cloudweather.dto.CurrentWeather;
import com.cloudweather.dto.DailyForecast;
import com.cloudweather.dto.WeatherResponse;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;
import java.util.List;

@RestController
@RequestMapping("/api")
public class WeatherController {

    // TEMPORARY STUB (Step 3.3): always returns the same sample data.
    // Replaced with real weather data in Step 3.6.
    @GetMapping("/weather")
    public WeatherResponse getWeather(@RequestParam String city) {
        return new WeatherResponse(
                "London", "GB", "imperial",
                new CurrentWeather(52.3, 49.1, 55, 46, "light rain", "10d",
                        81, 10.4, 1.2, 6.2, 1008),
                new AirQuality(2, "Fair"),
                List.of(
                        new DailyForecast(LocalDate.of(2026, 11, 29), 54, 45, "overcast clouds", "04d"),
                        new DailyForecast(LocalDate.of(2026, 11, 30), 51, 43, "light rain", "10d"),
                        new DailyForecast(LocalDate.of(2026, 12, 1), 49, 41, "scattered clouds", "03d")
                )
        );
    }
}