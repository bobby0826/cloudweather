package com.cloudweather.service;

/**
 * Translates Open-Meteo's WMO weather codes into a description and an
 * OpenWeather-style icon code, so the frontend can treat all data the same way.
 */
final class WeatherCodeMapper {

    record WeatherCondition(String description, String icon) {}

    private WeatherCodeMapper() {}

    static WeatherCondition fromWmo(int code) {
        return switch (code) {
            case 0 -> new WeatherCondition("clear sky", "01d");
            case 1 -> new WeatherCondition("mainly clear", "02d");
            case 2 -> new WeatherCondition("partly cloudy", "03d");
            case 3 -> new WeatherCondition("overcast", "04d");
            case 45, 48 -> new WeatherCondition("fog", "50d");
            case 51, 53, 55 -> new WeatherCondition("drizzle", "09d");
            case 56, 57 -> new WeatherCondition("freezing drizzle", "09d");
            case 61 -> new WeatherCondition("light rain", "10d");
            case 63 -> new WeatherCondition("moderate rain", "10d");
            case 65 -> new WeatherCondition("heavy rain", "10d");
            case 66, 67 -> new WeatherCondition("freezing rain", "13d");
            case 71 -> new WeatherCondition("light snow", "13d");
            case 73 -> new WeatherCondition("snow", "13d");
            case 75 -> new WeatherCondition("heavy snow", "13d");
            case 77 -> new WeatherCondition("snow grains", "13d");
            case 80, 81, 82 -> new WeatherCondition("rain showers", "09d");
            case 85, 86 -> new WeatherCondition("snow showers", "13d");
            case 95 -> new WeatherCondition("thunderstorm", "11d");
            case 96, 99 -> new WeatherCondition("thunderstorm with hail", "11d");
            default -> new WeatherCondition("unknown", "03d");
        };
    }
}