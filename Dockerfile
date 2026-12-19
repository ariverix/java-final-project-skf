# Build stage: compiler, tests and Maven are isolated from runtime.
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /build
COPY pom.xml ./
COPY config/checkstyle.xml config/checkstyle.xml
COPY src/ src/
RUN mvn --batch-mode --no-transfer-progress clean verify

# Runtime stage: JRE and executable classes/resources JAR only.
FROM eclipse-temurin:17-jre-jammy AS runtime
LABEL org.opencontainers.image.source="https://github.com/ariverix/java-final-project-skf" \
      org.opencontainers.image.title="Java link shortener"
WORKDIR /app
RUN groupadd --system --gid 10001 appuser \
    && useradd --system --uid 10001 --gid 10001 --no-create-home appuser \
    && mkdir -p /app/data \
    && chown -R appuser:appuser /app/data
COPY --from=build --chown=appuser:appuser /build/target/link-shortener-1.0.0.jar /app/app.jar
USER appuser
VOLUME ["/app/data"]
EXPOSE 8080
# Default is the original CLI from homework 1/2.
# --http starts the HTTP adapter, used in final-project deployment.
ENTRYPOINT ["java", "-cp", "/app/app.jar", "dev.ariverix.shortener.Main"]
