package com.cloudweather.service;

import com.cloudweather.client.OpenMeteoClient;
import com.cloudweather.client.OpenMeteoClient.Daily;
import com.cloudweather.client.OpenWeatherClient;
import com.cloudweather.client.OpenWeatherClient.CurrentResponse;
import com.cloudweather.client.OpenWeatherClient.Location;
import com.cloudweather.dto.AirQuality;
import com.cloudweather.dto.CurrentWeather;
import com.cloudweather.dto.DailyForecast;
import com.cloudweather.dto.WeatherResponse;
import com.cloudweather.exception.WeatherProviderException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Combines OpenWeather + Open-Meteo data into the single response our frontend expects. */
@Service
public class WeatherService implements AutoCloseable {

    private static final Logger log = LoggerFactory.getLogger(WeatherService.class);
    private static final double METERS_PER_MILE = 1609.344;
    private static final int DEFAULT_VISIBILITY_METERS = 10_000;

    private final OpenWeatherClient openWeather;
    private final OpenMeteoClient openMeteo;
    private final WeatherCache cache; // NEW

    // Java 21 virtual threads: lightweight threads, ideal for waiting on network calls.
    private final ExecutorService executor = Executors.newVirtualThreadPerTaskExecutor();

    public WeatherService(OpenWeatherClient openWeather, OpenMeteoClient openMeteo, WeatherCache cache) {
        this.openWeather = openWeather;
        this.openMeteo = openMeteo;
        this.cache = cache; // NEW
    }

    public WeatherResponse getWeather(String city) {
        // NEW: check the cache first. "London", "london", and "LONDON" share one entry.
        String cacheKey = city.toLowerCase(Locale.ROOT);
        Optional<WeatherResponse> cached = cache.get(cacheKey);
        if (cached.isPresent()) {
            log.info("Cache hit for {}", cached.get().city());
            return cached.get();
        }

        long start = System.nanoTime();

        // Step 1: city name -> coordinates (must happen first; everything else needs lat/lon)
        Location loc = openWeather.geocode(city);

        // Step 2: three independent calls, run at the same time
        CompletableFuture<CurrentResponse> currentFuture = CompletableFuture.supplyAsync(
                () -> openWeather.currentWeather(loc.lat(), loc.lon()), executor);

        CompletableFuture<Daily> forecastFuture = CompletableFuture.supplyAsync(
                () -> openMeteo.dailyForecast(loc.lat(), loc.lon()), executor);

        // Graceful degradation: if ONLY air quality fails, continue without it (index 0 = unavailable)
        CompletableFuture<Integer> aqiFuture = CompletableFuture.supplyAsync(
                () -> openWeather.airQualityIndex(loc.lat(), loc.lon()), executor)
                .exceptionally(ex -> {
                    log.warn("Air quality unavailable; continuing without it");
                    return 0;
                });

        // Step 3: wait for all three, then combine
        CurrentResponse current = await(currentFuture);
        Daily daily = await(forecastFuture);
        int aqi = await(aqiFuture);

        WeatherResponse response = new WeatherResponse(
                loc.name(),
                loc.country(),
                "imperial",
                toCurrentWeather(current, daily),
                toAirQuality(aqi),
                toForecast(daily));

        cache.put(cacheKey, response); // NEW: only successful responses are cached

        long elapsedMs = (System.nanoTime() - start) / 1_000_000;
        log.info("Weather lookup for {}, {} completed in {} ms (cache miss)", loc.name(), loc.country(), elapsedMs);
        return response;
    }

    /** Waits for a parallel task and re-throws its original exception (not a wrapped one). */
    private static <T> T await(CompletableFuture<T> future) {
        try {
            return future.join();
        } catch (CompletionException e) {
            if (e.getCause() instanceof RuntimeException runtime) {
                throw runtime;
            }
            throw new WeatherProviderException("Unexpected error while fetching weather");
        }
    }

    // ---------- Mapping provider data -> our API contract ----------

    private CurrentWeather toCurrentWeather(CurrentResponse c, Daily daily) {
        if (c == null || c.main() == null) {
            throw new WeatherProviderException("OpenWeather returned incomplete current weather");
        }

        CurrentResponse.Condition condition = (c.weather() != null && !c.weather().isEmpty())
                ? c.weather().get(0)
                : new CurrentResponse.Condition("unknown", "03d");

        int visibilityMeters = c.visibility() != null ? c.visibility() : DEFAULT_VISIBILITY_METERS;
        double visibilityMiles = Math.round(visibilityMeters / METERS_PER_MILE * 10) / 10.0;
        double windSpeed = c.wind() != null ? c.wind().speed() : 0;
        double temp = c.main().temp();

        return new CurrentWeather(
                temp,
                c.main().feelsLike(),
                valueAt(daily.maxTemps(), 0, temp),   // today's high from the daily forecast
                valueAt(daily.minTemps(), 0, temp),   // today's low from the daily forecast
                condition.description(),
                condition.icon(),
                c.main().humidity(),
                windSpeed,
                valueAt(daily.uvIndexMax(), 0, 0),    // today's max UV from Open-Meteo
                visibilityMiles,
                c.main().pressure());
    }

    private List<DailyForecast> toForecast(Daily d) {
        if (d.time() == null) {
            return List.of();
        }
        List<DailyForecast> days = new ArrayList<>();
        for (int i = 0; i < d.time().size(); i++) {
            WeatherCodeMapper.WeatherCondition condition = WeatherCodeMapper.fromWmo(intAt(d.weatherCode(), i));
            days.add(new DailyForecast(
                    LocalDate.parse(d.time().get(i)),
                    valueAt(d.maxTemps(), i, 0),
                    valueAt(d.minTemps(), i, 0),
                    condition.description(),
                    condition.icon()));
        }
        return days;
    }

    private AirQuality toAirQuality(int index) {
        String label = switch (index) {
            case 1 -> "Good";
            case 2 -> "Fair";
            case 3 -> "Moderate";
            case 4 -> "Poor";
            case 5 -> "Very poor";
            default -> "Unavailable";
        };
        return new AirQuality(index, label);
    }

    // ---------- Null-safe list helpers (provider data can have gaps) ----------

    private static double valueAt(List<Double> list, int i, double fallback) {
        return (list != null && i < list.size() && list.get(i) != null) ? list.get(i) : fallback;
    }

    private static int intAt(List<Integer> list, int i) {
        return (list != null && i < list.size() && list.get(i) != null) ? list.get(i) : -1;
    }

    /** Spring calls this on shutdown so background threads are cleaned up. */
    @Override
    public void close() {
        executor.close();
    }
}