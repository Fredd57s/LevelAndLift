ARG ARTIFACT_SOURCE=build
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY pom.xml .
COPY src/main src/main
RUN mvn -B -ntp -DskipTests package

FROM scratch AS local
COPY target/training-service.jar /build/target/training-service.jar

FROM ${ARTIFACT_SOURCE} AS artifact

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=artifact /build/target/training-service.jar app.jar
USER 10001:10001
EXPOSE 8082
ENTRYPOINT ["java","-jar","app.jar"]

