"use strict";

/* =========================================
   CloudWeather — app.js
   ========================================= */

// false = call our real Spring Boot API. Set to true to use built-in sample data
// (handy as a backup during a demo if the weather providers are down).
const USE_SAMPLE_DATA = false;
const API_BASE_URL = "/api/weather";

/* ---------- Sample data (same shape as our API) ---------- */
const SAMPLE_DATA = {
  "london": {
    city: "London", country: "GB", units: "imperial",
    current: { temperature: 52.3, feelsLike: 49.1, high: 55, low: 46,
               description: "light rain", icon: "10d", humidity: 81, windSpeed: 10.4,
               uvIndex: 1.2, visibility: 6.2, pressure: 1008 },
    airQuality: { index: 2, label: "Fair" },
    forecast: [
      { date: "2026-11-29", high: 54, low: 45, description: "overcast clouds",  icon: "04d" },
      { date: "2026-11-30", high: 51, low: 43, description: "light rain",       icon: "10d" },
      { date: "2026-12-01", high: 49, low: 41, description: "scattered clouds", icon: "03d" },
      { date: "2026-12-02", high: 50, low: 42, description: "clear sky",        icon: "01d" },
      { date: "2026-12-03", high: 53, low: 44, description: "moderate rain",    icon: "10d" },
      { date: "2026-12-04", high: 52, low: 43, description: "broken clouds",    icon: "04d" },
      { date: "2026-12-05", high: 48, low: 40, description: "clear sky",        icon: "01d" }
    ]
  },
  "tokyo": {
    city: "Tokyo", country: "JP", units: "imperial",
    current: { temperature: 59.0, feelsLike: 57.2, high: 62, low: 50,
               description: "clear sky", icon: "01d", humidity: 48, windSpeed: 6.9,
               uvIndex: 3.8, visibility: 6.2, pressure: 1019 },
    airQuality: { index: 1, label: "Good" },
    forecast: [
      { date: "2026-11-29", high: 61, low: 49, description: "clear sky",        icon: "01d" },
      { date: "2026-11-30", high: 58, low: 47, description: "few clouds",       icon: "02d" },
      { date: "2026-12-01", high: 55, low: 45, description: "broken clouds",    icon: "04d" },
      { date: "2026-12-02", high: 57, low: 46, description: "light rain",       icon: "10d" },
      { date: "2026-12-03", high: 60, low: 48, description: "clear sky",        icon: "01d" },
      { date: "2026-12-04", high: 62, low: 50, description: "few clouds",       icon: "02d" },
      { date: "2026-12-05", high: 59, low: 47, description: "scattered clouds", icon: "03d" }
    ]
  },
  "new york": {
    city: "New York", country: "US", units: "imperial",
    current: { temperature: 38.5, feelsLike: 31.0, high: 42, low: 33,
               description: "snow", icon: "13d", humidity: 72, windSpeed: 14.8,
               uvIndex: 0.8, visibility: 2.5, pressure: 996 },
    airQuality: { index: 3, label: "Moderate" },
    forecast: [
      { date: "2026-11-29", high: 40, low: 30, description: "light snow",      icon: "13d" },
      { date: "2026-11-30", high: 44, low: 34, description: "overcast clouds", icon: "04d" },
      { date: "2026-12-01", high: 47, low: 36, description: "clear sky",       icon: "01d" },
      { date: "2026-12-02", high: 45, low: 35, description: "thunderstorm",    icon: "11d" },
      { date: "2026-12-03", high: 41, low: 31, description: "mist",            icon: "50d" },
      { date: "2026-12-04", high: 38, low: 28, description: "snow",            icon: "13d" },
      { date: "2026-12-05", high: 43, low: 32, description: "few clouds",      icon: "02d" }
    ]
  }
};

/* ---------- Grab page elements by their id ---------- */
const form              = document.getElementById("search-form");
const cityInput         = document.getElementById("city-input");
const searchButton      = document.getElementById("search-button");
const loadingIndicator  = document.getElementById("loading");
const statusMessage     = document.getElementById("status-message");
const welcomeSection    = document.getElementById("welcome");
const currentSection    = document.getElementById("current-weather");
const highlightsSection = document.getElementById("highlights-section");
const forecastSection   = document.getElementById("forecast-section");
const forecastContainer = document.getElementById("forecast-container");

/* ---------- Input validation ---------- */
// Letters from any language (\p{L}), regular spaces, apostrophes, periods, commas, hyphens.
// Same rule as the backend (no tabs or newlines).
const CITY_PATTERN = /^[\p{L} '.,-]+$/u;

function validateCity(rawInput) {
  const city = rawInput.trim();
  if (city.length === 0) {
    return { ok: false, message: "Please enter a city name." };
  }
  if (city.length > 85) {
    return { ok: false, message: "City name is too long." };
  }
  if (!CITY_PATTERN.test(city)) {
    return { ok: false, message: "City names can only contain letters, spaces, hyphens, apostrophes, and periods." };
  }
  return { ok: true, city };
}

/* ---------- Data layer: the ONLY place that knows where data comes from ---------- */
async function getWeather(city) {
  if (USE_SAMPLE_DATA) {
    return getSampleWeather(city);
  }

  // encodeURIComponent makes any city name safe to put in a URL (spaces, accents, etc.)
  const url = `${API_BASE_URL}?city=${encodeURIComponent(city)}`;

  let response;
  try {
    response = await fetch(url, {
      headers: { Accept: "application/json" },
      signal: AbortSignal.timeout(10000) // give up after 10 seconds
    });
  } catch (error) {
    if (error.name === "TimeoutError") {
      throw new Error("The weather service is taking too long. Please try again.");
    }
    throw new Error("Can't reach the weather service. Check your connection and try again.");
  }

  let body = null;
  try {
    body = await response.json();
  } catch {
    // Response wasn't JSON (rare); handled below.
  }

  if (!response.ok) {
    // Our backend always sends {"status":..., "error":..., "message":"..."} on errors.
    throw new Error(body?.message || `Something went wrong (HTTP ${response.status}).`);
  }
  return body;
}

function getSampleWeather(city) {
  // Simulates a network request with a short delay, like a real API would have.
  return new Promise((resolve, reject) => {
    setTimeout(() => {
      const data = SAMPLE_DATA[city.toLowerCase()];
      if (data) {
        resolve(data);
      } else {
        reject(new Error(`City "${city}" not found. Sample data includes: London, Tokyo, New York.`));
      }
    }, 600);
  });
}

/* ---------- Formatting helpers ---------- */
function formatTemp(value) {
  return `${Math.round(value)}°F`;
}

function formatTempShort(value) {
  return `${Math.round(value)}°`;
}

function isValidIconCode(code) {
  return /^\d{2}[dn]$/.test(code);
}

function iconUrl(code) {
  // Only accept codes shaped like "10d" / "01n" — never put unchecked data into a URL.
  if (!isValidIconCode(code)) return "";
  return `https://openweathermap.org/img/wn/${code}@2x.png`;
}

function dayName(dateString) {
  // Add a time so the browser doesn't shift the date across time zones.
  const date = new Date(`${dateString}T12:00:00`);
  return date.toLocaleDateString("en-US", { weekday: "short" });
}

function formatTime(date) {
  return date.toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit" });
}

/* ---------- Weather-based background theme ---------- */
const ICON_THEMES = {
  "01": "clear",
  "02": "clouds", "03": "clouds", "04": "clouds",
  "09": "rain",   "10": "rain",
  "11": "storm",
  "13": "snow",
  "50": "mist"
};

function applyTheme(iconCode) {
  let theme = "";
  if (isValidIconCode(iconCode)) {
    // Icon codes ending in "n" mean nighttime at that location.
    theme = iconCode.endsWith("n") ? "night" : (ICON_THEMES[iconCode.slice(0, 2)] || "");
  }
  document.body.className = theme ? `theme-${theme}` : "";
}

/* ---------- Level helpers: turn numbers into labels + colors ---------- */
function uvLevel(uv) {
  // Standard WHO UV index categories
  if (uv < 3)  return { label: "Low",       level: "good" };
  if (uv < 6)  return { label: "Moderate",  level: "moderate" };
  if (uv < 8)  return { label: "High",      level: "poor" };
  if (uv < 11) return { label: "Very high", level: "bad" };
  return              { label: "Extreme",   level: "bad" };
}

function aqiLevel(index) {
  // Air quality index on a 1–5 scale (1 = Good, 5 = Very poor)
  const levels = { 1: "good", 2: "good", 3: "moderate", 4: "poor", 5: "bad" };
  return levels[index] || "moderate";
}

function visibilityLevel(miles) {
  if (miles >= 5) return { label: "Clear", level: "good" };
  if (miles >= 2) return { label: "Hazy",  level: "moderate" };
  return                 { label: "Poor",  level: "poor" };
}

function pressureLabel(hpa) {
  if (hpa > 1020) return "High";
  if (hpa < 1000) return "Low";
  return "Normal";
}

function setNote(element, text, level) {
  element.textContent = text;
  element.className = level ? `highlight-note level-${level}` : "highlight-note";
}

function setMeter(id, percent, level) {
  const meter = document.getElementById(id);
  const clamped = Math.min(100, Math.max(0, percent));
  meter.style.width = `${clamped}%`;
  meter.className = `meter-fill level-${level}`;
}

/* ---------- Rendering: put data onto the page ---------- */
function renderCurrent(data) {
  const c = data.current;
  document.getElementById("location-name").textContent = `${data.city}, ${data.country}`;
  document.getElementById("weather-description").textContent = c.description;
  document.getElementById("current-temp").textContent = formatTemp(c.temperature);
  document.getElementById("high-low").textContent = `H: ${formatTemp(c.high)}  ·  L: ${formatTemp(c.low)}`;
  document.getElementById("last-updated").textContent = `Updated ${formatTime(new Date())}`;
  document.getElementById("feels-like").textContent = formatTemp(c.feelsLike);
  document.getElementById("humidity").textContent = `${c.humidity}%`;
  document.getElementById("wind-speed").textContent = `${Math.round(c.windSpeed)} mph`;

  const icon = document.getElementById("weather-icon");
  icon.src = iconUrl(c.icon);
  icon.alt = c.description;

  currentSection.hidden = false;
}

function renderHighlights(data) {
  const c = data.current;

  const uv = uvLevel(c.uvIndex);
  document.getElementById("uv-value").textContent = Math.round(c.uvIndex);
  setNote(document.getElementById("uv-note"), uv.label, uv.level);
  setMeter("uv-meter", (c.uvIndex / 11) * 100, uv.level);

  const aqi = data.airQuality;
  if (aqi.index >= 1 && aqi.index <= 5) {
    const aqiLvl = aqiLevel(aqi.index);
    document.getElementById("aqi-value").textContent = aqi.index;
    setNote(document.getElementById("aqi-note"), `${aqi.label} (1–5 scale)`, aqiLvl);
    setMeter("aqi-meter", (aqi.index / 5) * 100, aqiLvl);
  } else {
    // Backend sends index 0 when the air quality provider failed (graceful degradation)
    document.getElementById("aqi-value").textContent = "–";
    setNote(document.getElementById("aqi-note"), "Unavailable", null);
    setMeter("aqi-meter", 0, "good");
  }

  const vis = visibilityLevel(c.visibility);
  document.getElementById("visibility-value").textContent = `${c.visibility.toFixed(1)} mi`;
  setNote(document.getElementById("visibility-note"), vis.label, vis.level);

  document.getElementById("pressure-value").textContent = `${Math.round(c.pressure)} hPa`;
  setNote(document.getElementById("pressure-note"), pressureLabel(c.pressure), null);

  highlightsSection.hidden = false;
}

function renderForecast(forecast) {
  forecastContainer.replaceChildren(); // clear old cards

  forecast.forEach((day, index) => {
    const card = document.createElement("div");
    card.className = index === 0 ? "card forecast-day today" : "card forecast-day";
    card.style.animationDelay = `${index * 60}ms`; // cards fade in one after another

    const name = document.createElement("p");
    name.className = "day-name";
    name.textContent = index === 0 ? "Today" : dayName(day.date);

    const img = document.createElement("img");
    img.src = iconUrl(day.icon);
    img.alt = day.description;

    const temps = document.createElement("p");
    temps.className = "temps";
    const high = document.createElement("span");
    high.textContent = formatTempShort(day.high);
    const low = document.createElement("span");
    low.className = "low";
    low.textContent = formatTempShort(day.low);
    temps.append(high, low);

    card.append(name, img, temps);
    forecastContainer.append(card);
  });

  forecastSection.hidden = false;
}

/* ---------- UI state helpers ---------- */
function hideResults() {
  currentSection.hidden = true;
  highlightsSection.hidden = true;
  forecastSection.hidden = true;
}

function setLoading(isLoading) {
  searchButton.disabled = isLoading;
  searchButton.textContent = isLoading ? "Searching…" : "Search";
  loadingIndicator.hidden = !isLoading;
  if (isLoading) {
    welcomeSection.hidden = true;
    hideResults(); // re-showing them later replays the fade-in animation
    clearStatus();
  }
}

function showError(message) {
  statusMessage.textContent = message;
  statusMessage.classList.add("error");
  hideResults();
  document.body.className = ""; // back to the default background
}

function clearStatus() {
  statusMessage.textContent = "";
  statusMessage.classList.remove("error");
}

/* ---------- Main flow: what happens when the user searches ---------- */
async function handleSearch(event) {
  event.preventDefault(); // stop the browser from reloading the page

  const result = validateCity(cityInput.value);
  if (!result.ok) {
    showError(result.message);
    return;
  }

  setLoading(true);
  try {
    const data = await getWeather(result.city);
    applyTheme(data.current.icon);
    renderCurrent(data);
    renderHighlights(data);
    renderForecast(data.forecast);
  } catch (error) {
    showError(error.message);
  } finally {
    setLoading(false);
  }
}

form.addEventListener("submit", handleSearch);

/* ---------- Suggestion buttons on the welcome card ---------- */
document.querySelectorAll(".suggestion").forEach((button) => {
  button.addEventListener("click", () => {
    cityInput.value = button.dataset.city;
    form.requestSubmit(); // runs the same validation + search as typing it in
  });
});
