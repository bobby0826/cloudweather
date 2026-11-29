package com.cloudweather.security;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Per-client rate limiting using a token bucket.
 * Applies ONLY to /api/** — health checks (/actuator/health) are never limited,
 * otherwise the load balancer could mark a healthy container as unhealthy.
 */
@Component
public class RateLimitFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(RateLimitFilter.class);
    private static final int MAX_TRACKED_CLIENTS = 10_000;

    private final int capacity;
    private final double refillPerNano;
    private final int trustedProxyCount;

    private final Map<String, TokenBucket> buckets = Collections.synchronizedMap(
            new LinkedHashMap<String, TokenBucket>(16, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, TokenBucket> eldest) {
                    return size() > MAX_TRACKED_CLIENTS; // memory stays bounded
                }
            });

    public RateLimitFilter(@Value("${ratelimit.requests-per-minute:20}") int requestsPerMinute,
                           @Value("${ratelimit.trusted-proxy-count:0}") int trustedProxyCount) {
        this.capacity = requestsPerMinute;
        this.refillPerNano = requestsPerMinute / 60_000_000_000.0; // tokens per nanosecond
        this.trustedProxyCount = trustedProxyCount;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !request.getRequestURI().startsWith("/api/");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                    FilterChain chain) throws ServletException, IOException {
        String clientIp = resolveClientIp(request);
        TokenBucket bucket = buckets.computeIfAbsent(clientIp, ip -> new TokenBucket(capacity, refillPerNano));

        if (bucket.tryConsume()) {
            chain.doFilter(request, response); // allowed: continue to the controller
            return;
        }

        log.warn("Rate limit exceeded for client {}", clientIp);
        response.setStatus(429);
        response.setHeader("Retry-After", "60");
        response.setContentType("application/json");
        response.setCharacterEncoding("UTF-8");
        response.getWriter().write(
                "{\"status\":429,\"error\":\"Too Many Requests\","
                + "\"message\":\"Too many searches. Please wait a minute and try again.\"}");
    }

    /**
     * Finds the real client IP.
     * Locally (trustedProxyCount = 0) we use the direct connection's address.
     * Behind proxies, each proxy APPENDS an IP to X-Forwarded-For. Clients can fake the
     * LEFT side of that header, so we count from the RIGHT and only trust entries
     * added by our own proxies (CloudFront + ALB = 2, configured in Phase 7).
     */
    private String resolveClientIp(HttpServletRequest request) {
        if (trustedProxyCount > 0) {
            String forwardedFor = request.getHeader("X-Forwarded-For");
            if (forwardedFor != null) {
                String[] parts = forwardedFor.split(",");
                int index = parts.length - trustedProxyCount;
                if (index >= 0) {
                    return sanitize(parts[index].trim());
                }
            }
        }
        return sanitize(request.getRemoteAddr());
    }

    /** Only allow characters that appear in IPv4/IPv6 addresses (prevents log injection). */
    private static String sanitize(String ip) {
        return (ip != null && ip.matches("[0-9a-fA-F:.]{1,45}")) ? ip : "unknown";
    }

    /** Each client gets a bucket of tokens; each request costs one; tokens refill over time. */
    private static final class TokenBucket {
        private final int capacity;
        private final double refillPerNano;
        private double tokens;
        private long lastRefill;

        TokenBucket(int capacity, double refillPerNano) {
            this.capacity = capacity;
            this.refillPerNano = refillPerNano;
            this.tokens = capacity;
            this.lastRefill = System.nanoTime();
        }

        synchronized boolean tryConsume() {
            long now = System.nanoTime();
            tokens = Math.min(capacity, tokens + (now - lastRefill) * refillPerNano);
            lastRefill = now;
            if (tokens >= 1) {
                tokens -= 1;
                return true;
            }
            return false;
        }
    }
}