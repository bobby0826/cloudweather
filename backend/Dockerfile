# syntax=docker/dockerfile:1

# ============ Stage 1: BUILD ============
# Full JDK + Maven wrapper: used only to compile. None of this ends up in the final image.
FROM eclipse-temurin:21-jdk AS build
WORKDIR /app

# Copy ONLY the build files first, then download dependencies.
# Docker caches this layer, so later rebuilds skip the download unless pom.xml changes.
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
RUN ./mvnw -q dependency:go-offline

# Now copy the source code and build the jar.
# Tests are skipped here: they need the API key, which must never be in the build.
COPY src/ src/
RUN ./mvnw -q package -DskipTests

# ============ Stage 2: RUN ============
# JRE only (smaller than the JDK): just enough to run Java, nothing to compile with.
FROM eclipse-temurin:21-jre

# Create an unprivileged user so the app never runs as root.
RUN groupadd --system app && useradd --system --gid app --no-create-home app

WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
RUN chown app:app app.jar

USER app
EXPOSE 8080

# Exec form (JSON array): Java runs as PID 1 and receives shutdown signals directly.
# MaxRAMPercentage lets the JVM size its memory based on the container's memory limit.
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75.0", "-jar", "/app/app.jar"]
