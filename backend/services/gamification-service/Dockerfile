ARG ARTIFACT_SOURCE=build
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY pom.xml .
COPY src/main src/main
RUN mvn -B -ntp -DskipTests package
FROM scratch AS local
COPY target/gamification-service.jar /build/target/gamification-service.jar
FROM ${ARTIFACT_SOURCE} AS artifact
FROM eclipse-temurin:21-jre
USER root
RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=artifact /build/target/gamification-service.jar app.jar
USER 10001:10001
EXPOSE 8083
HEALTHCHECK --interval=10s --timeout=5s --start-period=30s CMD curl -fsS http://127.0.0.1:8083/health || exit 1
ENTRYPOINT ["java","-jar","app.jar"]
