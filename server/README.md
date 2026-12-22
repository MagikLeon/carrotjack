# 巫术乱斗云端房间服务（纯 Dart / 纯内存 / 零数据库）

本服务直接复用主仓库的 `lib/engine/` 与 `lib/multiplayer/server/` 纯 Dart 代码，支持好友 6 位房间码异地开房、断线重连、房主自动移交与原房续战。

## 1. 本机快速试跑

在仓库根目录执行：

```powershell
dart run bin/wushu_server.dart --port 8080
```

健康检查：`http://127.0.0.1:8080/health`（返回 `{"ok":true,"protocolVersion":1,"rooms":0}`）。

## 2. Docker 部署（推荐，约 20MB 内存占用）

在仓库根目录构建并启动：

```bash
docker build -f server/Dockerfile -t wushu-brawl-server .
docker run -d --restart unless-stopped --name wushu-server -p 127.0.0.1:8080:8080 wushu-brawl-server
```

## 3. 配置 HTTPS / WSS（推荐用 Caddy）

参考 `server/Caddyfile.example`，将域名反代到 `127.0.0.1:8080` 后，客户端在「联机对战 → 好友异地开房」填写：

```text
wss://play.your-domain.com
```

即可建房生成 6 位房间码与好友异地联机。
