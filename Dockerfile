# Stage 1: build and verify the Java 17 application with Maven.
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /build
COPY pom.xml ./
COPY config/checkstyle.xml config/checkstyle.xml
COPY src/ src/
RUN mvn --batch-mode --no-transfer-progress clean verify

# Stage 2: runtime has only Java 17 JRE and the application JAR.
FROM eclipse-temurin:17-jre-jammy AS runtime
LABEL org.opencontainers.image.source="https://github.com/ariverix/java-final-project-skf" \
      org.opencontainers.image.title="Java link shortener" \
      org.opencontainers.image.description="Skillfactory homework: multi-stage Java container image"
WORKDIR /app
RUN groupadd --system --gid 10001 appuser \
    && useradd --system --uid 10001 --gid 10001 --no-create-home appuser \
    && mkdir -p /app/data \
    && chown -R appuser:appuser /app/data
COPY --from=build --chown=appuser:appuser /build/target/link-shortener-1.0.0.jar /app/app.jar
USER appuser
VOLUME ["/app/data"]
ENTRYPOINT ["java", "-cp", "/app/app.jar", "dev.ariverix.shortener.Main"]
