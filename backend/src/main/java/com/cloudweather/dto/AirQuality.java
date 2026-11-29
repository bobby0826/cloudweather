package com.cloudweather.dto;

/** Air quality index on a 1–5 scale (1 = Good, 5 = Very poor). */
public record AirQuality(int index, String label) {}