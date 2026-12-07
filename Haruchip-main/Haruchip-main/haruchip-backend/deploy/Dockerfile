FROM eclipse-temurin:21-jdk AS build
WORKDIR /workspace
COPY gradlew settings.gradle build.gradle ./
COPY gradle ./gradle
COPY src ./src
RUN chmod +x gradlew && ./gradlew --no-daemon bootJar

FROM eclipse-temurin:21-jre
RUN groupadd --system haruchip && useradd --system --gid haruchip haruchip \
    && mkdir -p /app/uploads && chown haruchip:haruchip /app/uploads
WORKDIR /app
COPY --from=build /workspace/build/libs/*-SNAPSHOT.jar /app/server.jar
USER haruchip
EXPOSE 8080
ENTRYPOINT ["java", "-Duser.timezone=UTC", "-jar", "/app/server.jar"]
