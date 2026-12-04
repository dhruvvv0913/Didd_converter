# Build from the repository root (not tested on this machine yet: Docker is not installed):
#   docker build -f apps/server/Dockerfile -t stormbound-server .
#   docker run -p 8080:8080 stormbound-server
# Keep replays and live rooms when the container is replaced (rooms come back on restart):
#   docker run -p 8080:8080 -v stormbound-data:/data -e SAVE_DIR=/data stormbound-server
FROM dart:stable AS build
WORKDIR /src
COPY pubspec.yaml ./
COPY packages/game_core packages/game_core
COPY apps/server apps/server
# The workspace also lists the Flutter app and the simulator; the server image needs neither.
RUN sed -i '/tools\/simulator/d;/apps\/client/d' pubspec.yaml && dart pub get
RUN dart compile exe apps/server/bin/server.dart -o /server

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /server /app/server
ENV PORT=8080
EXPOSE 8080
CMD ["/app/server"]
