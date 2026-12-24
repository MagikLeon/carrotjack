# 巫数乱斗：改 (`carrotjack`) 云端房间服务（纯 Dart / 纯内存 / 零数据库）

本服务直接复用主仓库的 `lib/engine/` 与 `lib/multiplayer/server/` 纯 Dart 代码，支持好友 6 位房间码异地开房、断线重连、房主自动移交与原房续战。

## 1. 本机快速试跑

在仓库根目录执行：

```powershell
dart run bin/carrotjack_server.dart --port 8080
```

健康检查：`http://127.0.0.1:8080/health`（返回 `{"ok":true,"protocolVersion":1,"rooms":0}`）。

## 2. Docker 部署（推荐，约 20MB 内存占用）

在仓库根目录构建并启动：

```bash
docker build -f server/Dockerfile -t carrotjack-server .
docker run -d --restart unless-stopped --name carrotjack-server -p 127.0.0.1:8080:8080 carrotjack-server
```

## 3. 配置 HTTPS / WSS（推荐用 Caddy）

参考 `server/Caddyfile.example`，将域名反代到 `127.0.0.1:8080` 后，客户端在「联机对战 → 好友异地开房」填写：

```text
wss://play.your-domain.com
```

即可建房生成 6 位房间码与好友异地联机。

## 4. 给客户端内置默认公网服务地址（可选，不入库）

如果你想打包给好友的 APK 无需手动填写服务器地址、同时不在界面上暴露你的服务器 IP/域名：

1. 将 [assets/config/multiplayer.example.json](../assets/config/multiplayer.example.json) 复制为同目录下的 `assets/config/multiplayer.local.json`（该文件已在 `.gitignore` 中忽略，不会提交到 Git）。
2. 在 `multiplayer.local.json` 中填写 `defaultCloudServerUrl`：
   ```json
   {
     "defaultCloudServerUrl": "wss://play.your-domain.com"
   }
   ```
   （也支持填 `ws://公网IP:8080`；未创建此文件时不影响正常编译与运行。）
3. 重新执行 `flutter run` 或 `flutter build apk --debug` 后，客户端「好友异地开房」输入框会保持空白并显示 **`已内置默认服 · 留空直连`**，好友留空即可直接建房/输入房间码加入，且连接报错时不会泄露真实地址；如需临时连接其他服务器，在输入框填入自定义地址即可覆盖，清空即恢复内置服。
4. CI 或命令行构建也支持用 `--dart-define=CLOUD_SERVER_URL=wss://...` 覆盖默认地址（优先级高于 `multiplayer.local.json`）。
