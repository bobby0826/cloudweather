package com.cloudweather.client;

import com.cloudweather.exception.WeatherProviderException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;

import java.time.Duration;
import java.util.function.Supplier;

/** Shared helpers for calling external APIs safely. */
final class ExternalApiSupport {

    private static final Logger log = LoggerFactory.getLogger(ExternalApiSupport.class);

    private ExternalApiSupport() {}

    /** Give up quickly instead of letting a slow provider freeze our app. */
    static SimpleClientHttpRequestFactory requestFactoryWithTimeouts() {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(3));
        factory.setReadTimeout(Duration.ofSeconds(5));
        return factory;
    }

    /**
     * Runs an external API call and converts any failure into a WeatherProviderException.
     * SECURITY: Spring's original exception messages can contain the full request URL,
     * which includes our API key. We log only the provider, operation, and status code,
     * and we do NOT attach the original exception, so the key can never reach the logs.
     */
    static <T> T call(String provider, String operation, Supplier<T> request) {
        try {
            return request.get();
        } catch (RestClientResponseException e) {
            log.warn("{} {} request failed with HTTP {}", provider, operation, e.getStatusCode().value());
            throw new WeatherProviderException(provider + " " + operation + " request failed");
        } catch (RestClientException e) {
            log.warn("{} {} request failed: {}", provider, operation, e.getClass().getSimpleName());
            throw new WeatherProviderException(provider + " " + operation + " request failed");
        }
    }
}