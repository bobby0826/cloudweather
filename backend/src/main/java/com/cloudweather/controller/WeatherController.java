package com.cloudweather.controller;

import com.cloudweather.dto.WeatherResponse;
import com.cloudweather.service.WeatherService;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api")
public class WeatherController {

    /**
     * Allowed: letters from any language (\p{L}), regular spaces, apostrophes, periods, commas, hyphens.
     * Deliberately NOT allowed: newlines/tabs (log injection), <>&= and other symbols.
     */
    private static final String CITY_PATTERN = "^[\\p{L} '.,-]+$";

    private final WeatherService weatherService;

    public WeatherController(WeatherService weatherService) {
        this.weatherService = weatherService;
    }

    @GetMapping("/weather")
    public WeatherResponse getWeather(
            @RequestParam
            @NotBlank
            @Size(max = 85)
            @Pattern(regexp = CITY_PATTERN)
            String city) {
        return weatherService.getWeather(city.strip());
    }
}