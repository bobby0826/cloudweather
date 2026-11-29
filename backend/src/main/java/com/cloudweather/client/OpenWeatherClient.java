package com.cloudweather.client;

import com.cloudweather.exception.CityNotFoundException;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

import java.util.List;

/** Talks to OpenWeather: geocoding, current weather, and air pollution. All free-plan endpoints. */
@Component
public class OpenWeatherClient {

    private static final String PROVIDER = "OpenWeather";

    private final RestClient restClient;
    private final String apiKey;

    public OpenWeatherClient(@Value("${openweather.base-url}") String baseUrl,
                             @Value("${openweather.api-key}") String apiKey) {
        if (apiKey == null || apiKey.isBlank()) {
            throw new IllegalStateException("OPENWEATHER_API_KEY is not set");
        }
        this.apiKey = apiKey;
        this.restClient = RestClient.builder()
                .baseUrl(baseUrl)
                .requestFactory(ExternalApiSupport.requestFactoryWithTimeouts())
                .build();
    }

    /** Converts a city name into coordinates plus the official name and country code. */
    public Location geocode(String city) {
        GeoResult[] results = ExternalApiSupport.call(PROVIDER, "geocoding", () ->
                restClient.get()
                        .uri("/geo/1.0/direct?q={city}&limit=1&appid={key}", city, apiKey)
                        .retrieve()
                        .body(GeoResult[].class));

        if (results == null || results.length == 0) {
            throw new CityNotFoundException(city);
        }
        GeoResult r = results[0];
        return new Location(r.name(), r.country(), r.lat(), r.lon());
    }

    /** Current conditions in imperial units (°F, mph). */
    public CurrentResponse currentWeather(double lat, double lon) {
        return ExternalApiSupport.call(PROVIDER, "current weather", () ->
                restClient.get()
                        .uri("/data/2.5/weather?lat={lat}&lon={lon}&units=imperial&appid={key}", lat, lon, apiKey)
                        .retrieve()
                        .body(CurrentResponse.class));
    }

    /** Air quality index on a 1–5 scale. */
    public int airQualityIndex(double lat, double lon) {
        AirResponse response = ExternalApiSupport.call(PROVIDER, "air pollution", () ->
                restClient.get()
                        .uri("/data/2.5/air_pollution?lat={lat}&lon={lon}&appid={key}", lat, lon, apiKey)
                        .retrieve()
                        .body(AirResponse.class));

        if (response == null || response.list() == null || response.list().isEmpty()) {
            return 0; // 0 = unknown; the service layer handles it
        }
        return response.list().get(0).main().aqi();
    }

    // ---------- Shapes of OpenWeather's JSON (only the fields we use) ----------

    public record Location(String name, String country, double lat, double lon) {}

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record GeoResult(String name, String country, double lat, double lon) {}

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record CurrentResponse(List<Condition> weather, Main main, Integer visibility, Wind wind) {

        @JsonIgnoreProperties(ignoreUnknown = true)
        public record Condition(String description, String icon) {}

        @JsonIgnoreProperties(ignoreUnknown = true)
        public record Main(double temp,
                           @JsonProperty("feels_like") double feelsLike,
                           int pressure,
                           int humidity) {}

        @JsonIgnoreProperties(ignoreUnknown = true)
        public record Wind(double speed) {}
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record AirResponse(List<AirEntry> list) {

        @JsonIgnoreProperties(ignoreUnknown = true)
        public record AirEntry(AirMain main) {}

        @JsonIgnoreProperties(ignoreUnknown = true)
        public record AirMain(int aqi) {}
    }
}