# 联机系统指南与防踩坑约束

本文记录**联机一阶段已落地**的模块边界、权威协议、节奏对齐与高危踩坑点，供后续维护与二期扩展直接参照。部署命令详见 [server/README.md](../server/README.md)。

## 1. 模块边界与纯 Dart 隔离

```text
lib/multiplayer/
├── models/room_models.dart        # 纯 Dart：RoomSnapshot / RoomSeat / RoomConfig（MatchRulesConfig 别名）/ SeatPresence
├── protocol/                      # 纯 Dart：协议版本 kMultiplayerProtocolVersion 与 JSON 消息编解码
├── server/                        # 纯 Dart 零第三方依赖：RoomActor / RoomManager / WsRoomServer (dart:io)
├── client/                        # 客户端专用：MpClient (web_socket_channel) / LocalServerConfig
└── lan/lan_discovery.dart         # 局域网 UDP 信标广播与发现（配手输 IP:端口 兜底）
```

- **单套权威服务端共用**：局域网模式直接把 `WsRoomServer` 内嵌进房主 App（`singleRoomMode: true`），公网好友房通过 [bin/carrotjack_server.dart](../bin/carrotjack_server.dart) + [server/Dockerfile](../server/Dockerfile) 独立编译原生二进制（纯内存、约 20 MB、零数据库、暴露 `/ws` 与 `/health`）。
- **纯 Dart 隔离红线**：`lib/engine/`、`lib/multiplayer/{models,protocol,server}/` 与 `bin/carrotjack_server.dart` **严禁**引入 Flutter、`material_ui`、`audioplayers` 或 `web_socket_channel`。全桌共享对局规则模型 `MatchRulesConfig`（`RoomConfig` 为其类型别名）及共享枚举（如 `AnimationSpeed`、`TurnTimerPreset`）统一收口在 `lib/engine/config/game_balance_config.dart`，后续新增对局规则仅需扩展该模型与共享 UI 组件 `PresetOptionRow`。
- **服务端 SDK 下限约束**：[server/server_pubspec.yaml](../server/server_pubspec.yaml) 必须保持 `sdk: '>=3.12.0 <4.0.0'`（启用私有命名参数 `required this._config` 等 Dart 3.12+ 语法，避免 `dart compile exe` 在 Docker 中失败）。
- **协议版本 `v4` 与规则开关全链路透传**：`kMultiplayerProtocolVersion` 保持 `4`（`MatchRulesConfig` / `EngineJson` 涵盖 `enableRoundModifiers`、`maxStepsPerRound`、`quanYuanZhengZhaoFreePacksPerShop`、`PlayerState.freeAllPacksUsedThisShop`（兼容读取旧 `bool` 键）、`PlayingCard.emberTier` / `isBlindHidden`、`GameState` 异变调度与 `blindRevealedPlayerIds` 字段、`ShopState` 夜市免费刷新与折扣价、`ChangeOption.disabledReason`、`TriggerEvent.modifierId` / `isBlindCardReveal`，以及狂想三期条件省略写出 + 缺省默认值兼容反序列化字段：`PlayerState` 的 `roundStartEmberIds` / `guiYiUsedThisRound` / `ceFengUsedThisRound` / `faceCardsDrawnThisRound` / `xieTongTriggersThisRound`、`GameState.emberCoolingResolvedThisRound`、`TriggerEvent` 的 4 项 `emberCooling*` 可选起止元数据（轮末冷却与抽牌传出共用）、`GameBalanceConfig` 的 3 项空投参数 `emberAirdropMaxGlobalEmbers` / `emberAirdropLeaderTopWindow` / `emberAirdropExtraPointsBonus`；旧 `RoundSettlementRecord.emberCoolingNotes` 已移除，反序列化忽略旧键），旧协议客户端握手会被服务端拒绝并提示升级。`cardPoolMode`、`matchFormat` 与 `enableRoundModifiers` 均经由 `RoomLobbyScreen` 房主配置 → `UpdateRoomConfigClientMessage` → `RoomActor` 写入 `RoomConfig` 并广播 `RoomSnapshot` → 开局经 `toGameBalanceConfig()` 注入 `GameEngine` → 局内由 `MatchUiMeta.hostRulesOverride` 回显于 `RulesSettingsScreen`（`房主统一控制` 只读锁定）。

## 2. 房间状态机、身份与防作弊投影

- **身份与断线重连**：采用免登录本地持久化 `deviceToken` + 自定义昵称（`lib/state/player_profile_provider.dart`）。同一 `deviceToken` 重连可无缝恢复原席位并拉取最新权威快照。
- **意外断线 vs 主动离场**（严格区分）：
  - **意外断线**：保留席位、**绝不启用 AI 替玩家花钱或改牌库**；阶段超时由服务端执行非破坏兜底（自动停牌、保留回溯牌、跳过未完卡包/变化包并就绪商店）。在「无限时间」档位下，仅当阻塞当前进度的真人掉线时才启动 20s 宽限倒计时防死锁。
  - **主动离场**：对局中提交 `LeaveRoomClientMessage` 视为弃权，服务端立即派发**仅服务端允许的** `ConvertSeatToAiAction` 将该席位永久转为 `[AI]` 接管，其余玩家零等待。
- **反作弊裁剪与火种/《盲盒牌桌》防泄密投影**：`StateProjector`（`lib/engine/projection/state_projector.dart`）推送前确定性重排全员 `drawPile`（含自己，同时成对写入 `drawPileProjected: true` 与 `topDrawEnchantment` 给卡背视觉，避免真实牌库顶无附术时 `visibleTopDrawEnchantment` 错误回退到重排后的 `drawPile.first.enchantment`；**凡顶牌为 `CardEnchantment.ember` 一律脱敏为 `null`**，与单机 `visibleTopDrawEnchantment` 同口径确保连本人也无法窥视牌堆顶火种）、把对手未揭晓决策隐藏为 `StepDecision.lockedHidden`，并裁剪他人商店与交互候选牌；同时对全席位（含自己）统一清空内部状态 `PlayerState.shopSeenBlessingCounts` 与 `PlayerState.roundStartEmberIds`（空集合省略出线）；常规轮对所有视角原样保留公开回合状态 `sevenTransgressionCount`、`colossusOverstepTriggeredThisRound` 与定轮积分统计字段，而商店私有计数 `PlayerState.freeAllPacksUsedThisShop`（对手裁剪置 `0`）与《全员征召》战利品 `ShopState.lastPackLoot` 仅对本人保留、对对手裁剪置空。
  - **《盲盒牌桌》单/联机同源逐席投影**：以 `GameState.isPlayerBlindHiddenFor(playerId, viewerId)` 与 `hasAnyBlindHiddenOpponentFor(viewerId)` 为单一真源，脱敏范围同时覆盖 `stepDecision` / `resolvingStep` **及 `settlingEffects`**（按 `GameState.blindRevealedPlayerIds` 顺时针逐席解封，彻底杜绝最后一抽切入结算瞬间提前泄密与未揭示席位跨席 `seatDeltas` 漏分）。对仍处于暗置态的对手（含已爆牌未轮到席位），`StateProjector.projectForViewer` 将 `hand` / `discardedThisRound` 替换为保留真实 `card.id` 的 `isBlindHidden: true` 占位牌（火种卡背亦脱敏为 `null`）、`drawPile` 替换为等长合成 ID 暗牌防差集反推、清空 `roundPointAdjustment` / `sevenTransgressionCount` / `roundLogs`、将 4 项轮次计数（`guiYiUsedThisRound` / `ceFengUsedThisRound` / `faceCardsDrawnThisRound` / `xieTongTriggersThisRound`）归零或置 `false` 并脱敏当轮 `battleLog`（含《“归一”》《册封》《协同作战》《聚沙成塔》日志行）与 `playbackSeatSnapshots`；同时经 `StateProjector.projectEventsForViewer` 脱敏未揭示对手的抽牌/`“归一”`/`册封`/`换血`/`裁军`/`回溯`弃牌/爆牌/`命结`/`巨像越界` 等事件牌面与分数快照（保留 `emberCooling*` 公开起止元数据，`RoomActor._sendMatchUpdateToPlayer` 与 `LocalMatchDriver._viewState` 统一复用）。
- **结算与商店联机节奏**：结算标准档 `5s` / 宽松档 `8s`，仅等待存活真人确认（`requiredCount = 存活真人数`）；商店点击「下一轮」后不可反悔并立刻收起商店回到牌桌等待。

## 3. 服务端节拍与客户端动画对齐（重要！）

- **房主统控动画速率与开轮固定 1x 节拍**：`RoomConfig.animationSpeed`（`0.5x / 1x / 2x`）由房主在大厅设定，同步缩放服务端步进等待与全员客户端播放速率；联机对局内 `RulesSettingsScreen` 置灰锁定赛制模式、卡池模式、动画速率、商店体系偏好与单机专属 AI 设置。每轮进入新轮首张发牌前，`RoomActor` 额外叠加固定的 `RoomTimingConfig.roundStartBannerBeatMs`（默认 `1200ms`，不随单个客户端倍速缩放；`RoomTimingConfig.fastTest` 下显式为 `0ms` 以保持测试毫秒级运行），留出开轮浮窗展示时间，客户端仍可随时点击本地横幅提前收起。
- **单批事件时长必须双端同步**：`RoomActor._clientEventDurationMs`（经纯 Dart `clientEventDurationMsForSpeed`，见 [room_actor.dart](../lib/multiplayer/server/room_actor.dart)）镜像 `MatchAnimationTimings.eventDurationMs`（[animation_timings.dart](../lib/state/animation_timings.dart)），按本批 `events` 各自真实动画耗时累加等待（飞牌 300ms / 盲盒逐席翻牌两段 `scaleMs(520, speed) + 30ms + scaleMs(320, speed)` 即 `1x = 870ms` / 火种传递与轮末冷却 `isEmberTransferEvent`（覆盖 `isEmberCoolingEvent` 与 `isEmberPassEvent`）两段 `scaleMs(480, speed) + 30ms + scaleMs(260, speed)` 即 `1x = 770ms` / 黄金·王国·火种一次性消耗翻面 990ms / 弃牌 550ms / 连删 / 防爆 820ms / 爆牌 640ms / 祝福与火种奖励·炸膛结果停留 660ms）。**以后新增或调整局内事件动画时长时，须同步更新这两处**（`RoomTimingConfig.fastTest` 关闭精确耗时以保持测试毫秒级运行）。
- **客户端追帧阈值**：`RemoteMatchDriver._playPendingEvents`（[remote_match_driver.dart](../lib/state/remote_match_driver.dart)）仅在严重积压（剩余队列 `>= 10`）或已跨入 `roundSettlement / shop / matchOver` 时才临时 2x 追帧；**切勿**调低至 `>= 3` 或包含 `stepDecision`，否则多祝福抽牌会误触发快进。

## 4. 内置默认公网地址（隐私与不入库机制）

- 仓库提供入库模板 [assets/config/multiplayer.example.json](../assets/config/multiplayer.example.json)（字段 `defaultCloudServerUrl`），个人真实地址放在同目录的 `assets/config/multiplayer.local.json`（已在 `.gitignore` 中忽略；目录 `assets/config/` 已注册在 `pubspec.yaml`，缺省文件不影响克隆者编译运行）。
- 读取优先级：`--dart-define=CLOUD_SERVER_URL` > `assets/config/multiplayer.local.json` > 空（见 `lib/multiplayer/client/local_server_config.dart`）。
- **防泄漏原则**：检测到内置服时，输入框保持空白并展示 `已内置默认服 · 留空直连`，玩家留空点建房/加入即静默直连；`PlayerProfileNotifier` 不把内置地址写死到本地磁盘（以后换域名重打包自动生效）；连接失败传 `maskEndpointInError: true`，报错横幅绝不打印底层 `SocketException` 里的 IP/端口。
- **Release 正式包提示**：Android 9+ Release 包默认禁明文 `ws://`，公网长期使用建议配域名 + Caddy 走 `wss://`（仅 Debug 包或开启 `usesCleartextTraffic` 时支持裸 IP `ws://`）。

## 5. 联机相关高危踩坑记录

1. **`RoomLobbyScreen` 退出必须单次 `pop` 防重入**：`leaveAndDisconnect()` 清空 `room` 会同步触发 `ref.listen` 执行 `pop`，若按钮回调再 `pop` 会连弹两层直回首页；必须统一走 `_popLobbyOnce()`（带 `_hasPopped` 守卫），并在对局返回大厅且 `room == null` 时补一次安全退出。
2. **结算「继续观战」必须校验 `requiredCount > 0`**：`MatchScreen` 仅在 `localEliminated && !isMatchOver && requiredCount > 0` 时本地收起结算弹窗；当 `requiredCount == 0`（单机淘汰观战，或联机全员真人阵亡只剩 AI 互打）必须调用 `controller.proceedFromSettlement()`，否则牌局永久停在 `roundSettlement`。
3. **弹窗内 `TextEditingController` 须放进独立 `StatefulWidget`**：不要在 `showDialog` 外部创建并在 `finally` 中 `dispose()`，退场动画未结束即销毁会触发 `_dependents.isEmpty` 断言崩溃（参考 `multiplayer_entry_screen.dart` 的 `_NicknameEditDialog`）。
4. **商店阶段状态与牌库弹窗口径**：`GamePhase.shop` 下 `resolveSeatStatus` 统一返回 `shopReady`（牌桌 & 成员栏绿标 `已就绪`）或 `shopPreparing`（仅成员栏灰标 `准备中`，牌桌不显示），绝不残留上一轮 `停牌 / 爆牌`；商店与终局阶段打开「牌库」弹窗仅展示 `permanentDeck`，排除上一轮临时牌。
5. **局内 UI 严禁写 `if (isMultiplayer)`**：所有单/联机差异必须收敛为 `MatchViewState` / `MatchUiMeta` 数据字段（`phaseDeadline`、`seatPresence`、`hostRulesOverride` 等；`hostRulesOverride != null` 即表示房主统控并自动回显全部房主规则），网络异常遮罩统一留在外层 `ConnectionOverlay`。
