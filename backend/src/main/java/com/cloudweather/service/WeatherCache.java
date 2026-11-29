package com.cloudweather.service;

import com.cloudweather.dto.WeatherResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;

/**
 * A small in-memory cache with:
 *  - TTL: entries expire after a set time (weather data changes, so it can't be cached forever)
 *  - LRU eviction: when full, the least recently used city is removed (memory stays bounded)
 * Each running container has its own copy of this cache.
 */
@Component
public class WeatherCache {

    private record Entry(WeatherResponse value, Instant expiresAt) {}

    private final Duration ttl;
    private final Map<String, Entry> entries;

    public WeatherCache(@Value("${weather.cache.ttl-minutes:10}") long ttlMinutes,
                        @Value("${weather.cache.max-entries:500}") int maxEntries) {
        this.ttl = Duration.ofMinutes(ttlMinutes);
        // accessOrder = true makes LinkedHashMap track "least recently used" order.
        this.entries = Collections.synchronizedMap(new LinkedHashMap<String, Entry>(16, 0.75f, true) {
            @Override
            protected boolean removeEldestEntry(Map.Entry<String, Entry> eldest) {
                return size() > maxEntries;
            }
        });
    }

    public Optional<WeatherResponse> get(String key) {
        Entry entry = entries.get(key);
        if (entry == null) {
            return Optional.empty();
        }
        if (Instant.now().isAfter(entry.expiresAt())) {
            entries.remove(key);
            return Optional.empty();
        }
        return Optional.of(entry.value());
    }

    public void put(String key, WeatherResponse value) {
        entries.put(key, new Entry(value, Instant.now().plus(ttl)));
    }
}