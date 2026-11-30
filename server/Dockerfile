# Build from the REPO ROOT:  docker build -f server/Dockerfile -t tongits-server .
FROM gradle:8.7-jdk17 AS build
WORKDIR /src
COPY . .
RUN gradle -p server installDist --no-daemon

FROM eclipse-temurin:17-jre
COPY --from=build /src/server/build/install/tongits-server /app
ENV PORT=8080
EXPOSE 8080
CMD ["/app/bin/tongits-server"]
