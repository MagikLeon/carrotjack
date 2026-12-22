# Build from repository root:
#   docker build -f server/Dockerfile -t wushu-brawl-server .
# Run:
#   docker run -d --name wushu-server -p 8080:8080 wushu-brawl-server

FROM dart:stable AS build

WORKDIR /app
COPY server/server_pubspec.yaml pubspec.yaml
COPY lib/engine lib/engine
COPY lib/multiplayer/models lib/multiplayer/models
COPY lib/multiplayer/protocol lib/multiplayer/protocol
COPY lib/multiplayer/server lib/multiplayer/server
COPY bin/wushu_server.dart bin/wushu_server.dart

RUN dart pub get --offline || dart pub get
RUN dart compile exe bin/wushu_server.dart -o /app/wushu_server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/wushu_server /usr/local/bin/wushu_server

ENV HOST=0.0.0.0
ENV PORT=8080
EXPOSE 8080

ENTRYPOINT ["/usr/local/bin/wushu_server"]
