package com.cloudweather.dto;

import java.time.LocalDate;

public record DailyForecast(
        LocalDate date,
        double high,
        double low,
        String description,
        String icon
) {}