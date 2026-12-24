# Build from repository root:
#   docker build -f server/Dockerfile -t carrotjack-server .
# Run:
#   docker run -d --name carrotjack-server -p 8080:8080 carrotjack-server

FROM dart:stable AS build

WORKDIR /app
COPY server/server_pubspec.yaml pubspec.yaml
COPY lib/engine lib/engine
COPY lib/multiplayer/models lib/multiplayer/models
COPY lib/multiplayer/protocol lib/multiplayer/protocol
COPY lib/multiplayer/server lib/multiplayer/server
COPY bin/carrotjack_server.dart bin/carrotjack_server.dart

RUN dart pub get --offline || dart pub get
RUN dart compile exe bin/carrotjack_server.dart -o /app/carrotjack_server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/carrotjack_server /usr/local/bin/carrotjack_server

ENV HOST=0.0.0.0
ENV PORT=8080
EXPOSE 8080

ENTRYPOINT ["/usr/local/bin/carrotjack_server"]
