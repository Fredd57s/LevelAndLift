ARG ARTIFACT_SOURCE=build
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY services/training-service/pom.xml services/training-service/pom.xml
COPY services/training-service/src/main services/training-service/src/main
COPY features/athlete-profile features/athlete-profile
RUN mvn -B -ntp -f services/training-service/pom.xml -DskipTests package
FROM scratch AS local
COPY services/training-service/target/training-service.jar /build/services/training-service/target/training-service.jar
FROM ${ARTIFACT_SOURCE} AS artifact
FROM eclipse-temurin:21-jre
# The Temurin runtime already supplies curl; verify it without reinstalling packages.
RUN curl --version
WORKDIR /app
COPY --from=artifact /build/services/training-service/target/training-service.jar app.jar
USER 10001:10001
EXPOSE 8082
HEALTHCHECK --interval=10s --timeout=5s --start-period=30s CMD curl -fsS http://127.0.0.1:8082/health || exit 1
ENTRYPOINT ["java","-jar","app.jar"]
