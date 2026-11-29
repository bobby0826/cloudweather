package com.cloudweather.client;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

import java.util.List;

/** Talks to Open-Meteo for the 7-day forecast and UV index. No API key needed. */
@Component
public class OpenMeteoClient {

    private static final String PROVIDER = "Open-Meteo";

    private final RestClient restClient;

    public OpenMeteoClient(@Value("${openmeteo.base-url}") String baseUrl) {
        this.restClient = RestClient.builder()
                .baseUrl(baseUrl)
                .requestFactory(ExternalApiSupport.requestFactoryWithTimeouts())
                .build();
    }

    /** 7 days of highs, lows, weather codes, and max UV, in °F and the city's local time zone. */
    public Daily dailyForecast(double lat, double lon) {
        ForecastResponse response = ExternalApiSupport.call(PROVIDER, "forecast", () ->
                restClient.get()
                        .uri("/v1/forecast?latitude={lat}&longitude={lon}"
                                + "&daily=weather_code,temperature_2m_max,temperature_2m_min,uv_index_max"
                                + "&temperature_unit=fahrenheit&timezone=auto&forecast_days=7", lat, lon)
                        .retrieve()
                        .body(ForecastResponse.class));

        if (response == null || response.daily() == null) {
            throw new com.cloudweather.exception.WeatherProviderException("Open-Meteo returned no forecast");
        }
        return response.daily();
    }

    // ---------- Shapes of Open-Meteo's JSON (only the fields we use) ----------

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record ForecastResponse(Daily daily) {}

    /** Open-Meteo returns parallel lists: index 0 = today, index 1 = tomorrow, and so on. */
    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Daily(List<String> time,
                        @JsonProperty("weather_code") List<Integer> weatherCode,
                        @JsonProperty("temperature_2m_max") List<Double> maxTemps,
                        @JsonProperty("temperature_2m_min") List<Double> minTemps,
                        @JsonProperty("uv_index_max") List<Double> uvIndexMax) {}
}