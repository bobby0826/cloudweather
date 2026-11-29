package com.cloudweather.dto;

/** The JSON body returned for every error, e.g. {"status":404,"error":"Not Found","message":"..."} */
public record ApiError(int status, String error, String message) {}