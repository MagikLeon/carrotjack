import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../multiplayer/lan/lan_discovery.dart';
import '../../multiplayer/models/room_models.dart';
import '../../state/match_controller.dart';
import '../../state/multiplayer_controller.dart';
import '../../state/player_profile_provider.dart';
import '../theme/endfield_theme.dart';
import 'room_lobby_screen.dart';

/// YHMX industrial-blueprint multiplayer entry hub supporting both
/// zero-server LAN rooms and 6-char Cloud friend rooms over the same protocol.
class MultiplayerEntryScreen extends ConsumerStatefulWidget {
  const MultiplayerEntryScreen({super.key});

  @override
  ConsumerState<MultiplayerEntryScreen> createState() =>
      _MultiplayerEntryScreenState();
}

class _MultiplayerEntryScreenState
    extends ConsumerState<MultiplayerEntryScreen> {
  late MultiplayerEntryTab _tab;
  bool _userSelectedTab = false;
  late final TextEditingController _lanAddressCtrl;
  late final TextEditingController _cloudUrlCtrl;
  late final TextEditingController _roomCodeCtrl;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(playerProfileProvider);
    _tab = profile.preferredMultiplayerTab;
    _lanAddressCtrl = TextEditingController();
    _cloudUrlCtrl = TextEditingController(text: profile.cloudServerUrl);
    _roomCodeCtrl = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tab == MultiplayerEntryTab.lan) {
        unawaited(
          ref.read(multiplayerControllerProvider.notifier).startLanScan(),
        );
      }
    });
  }

  @override
  void dispose() {
    _lanAddressCtrl.dispose();
    _cloudUrlCtrl.dispose();
    _roomCodeCtrl.dispose();
    super.dispose();
  }

  void _playClick() {
    SoundService.instance.play(
      GameSfx.uiClick,
      enabled: ref.read(appSettingsProvider).sfxEnabled,
    );
  }

  Future<void> _openRoomLobby() async {
    if (!mounted) return;
    await ref.read(multiplayerControllerProvider.notifier).stopLanScan();
    if (!mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const RoomLobbyScreen()));
    if (mounted && _tab == MultiplayerEntryTab.lan) {
      unawaited(
        ref.read(multiplayerControllerProvider.notifier).startLanScan(),
      );
    }
  }

  void _selectTab(MultiplayerEntryTab tab, {required bool persist}) {
    final mpCtrl = ref.read(multiplayerControllerProvider.notifier);
    if (_tab != tab) {
      setState(() => _tab = tab);
    }
    if (persist) {
      _userSelectedTab = true;
      unawaited(
        ref
            .read(playerProfileProvider.notifier)
            .setPreferredMultiplayerTab(tab),
      );
    }
    unawaited(
      tab == MultiplayerEntryTab.lan
          ? mpCtrl.startLanScan()
          : mpCtrl.stopLanScan(),
    );
  }

  Future<void> _showNicknameDialog() async {
    final profile = ref.read(playerProfileProvider);
    final result = await showDialog<String>(
      context: context,
      barrierColor: const Color(0xC410181F),
      builder: (_) => _NicknameEditDialog(initialNickname: profile.nickname),
    );
    if (result != null && result.isNotEmpty && mounted) {
      await ref.read(playerProfileProvider.notifier).setNickname(result);
    }
  }

  Future<void> _onHostLan() async {
    _playClick();
    final ok = await ref
        .read(multiplayerControllerProvider.notifier)
        .hostLanRoom();
    if (ok) {
      await _openRoomLobby();
    }
  }

  Future<void> _onJoinLanBeacon(LanRoomBeacon beacon) async {
    _playClick();
    final ok = await ref
        .read(multiplayerControllerProvider.notifier)
        .joinLanRoom(wsUri: beacon.wsUri, roomCode: beacon.roomCode);
    if (ok) {
      await _openRoomLobby();
    }
  }

  Future<void> _onJoinLanManual() async {
    _playClick();
    final uri = parseMultiplayerEndpointUri(
      _lanAddressCtrl.text,
      defaultSecure: false,
      defaultPort: kDefaultLanWsPort,
    );
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入有效的局域网地址（例如 192.168.1.8:41236）')),
      );
      return;
    }
    final ok = await ref
        .read(multiplayerControllerProvider.notifier)
        .joinLanRoom(wsUri: uri);
    if (ok) {
      await _openRoomLobby();
    }
  }

  Future<void> _onCreateCloudRoom() async {
    _playClick();
    final profile = ref.read(playerProfileProvider);
    final profileNotifier = ref.read(playerProfileProvider.notifier);
    final rawInput = _cloudUrlCtrl.text.trim();
    final usingBuiltIn = rawInput.isEmpty && profile.hasBuiltInCloudServer;
    final effectiveRawUrl = usingBuiltIn
        ? profileNotifier.builtInCloudServerUrl
        : rawInput;
    final uri = parseMultiplayerEndpointUri(
      effectiveRawUrl,
      defaultSecure: true,
      defaultPort: 8080,
    );
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写公网联机服务器地址（例如 wss://your-host.com）')),
      );
      return;
    }
    await profileNotifier.setCloudServerUrl(rawInput);
    final ok = await ref
        .read(multiplayerControllerProvider.notifier)
        .createCloudRoom(wsUri: uri, maskEndpointInError: usingBuiltIn);
    if (ok) {
      await _openRoomLobby();
    }
  }

  Future<void> _onJoinCloudRoom() async {
    _playClick();
    final profile = ref.read(playerProfileProvider);
    final profileNotifier = ref.read(playerProfileProvider.notifier);
    final rawInput = _cloudUrlCtrl.text.trim();
    final usingBuiltIn = rawInput.isEmpty && profile.hasBuiltInCloudServer;
    final effectiveRawUrl = usingBuiltIn
        ? profileNotifier.builtInCloudServerUrl
        : rawInput;
    final code = _roomCodeCtrl.text.trim().toUpperCase();
    final uri = parseMultiplayerEndpointUri(
      effectiveRawUrl,
      defaultSecure: true,
      defaultPort: 8080,
    );
    if (uri == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先填写公网联机服务器地址')));
      return;
    }
    if (code.length < 4) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请输入 6 位房间码')));
      return;
    }
    await profileNotifier.setCloudServerUrl(rawInput);
    final ok = await ref
        .read(multiplayerControllerProvider.notifier)
        .joinCloudRoom(
          wsUri: uri,
          roomCode: code,
          maskEndpointInError: usingBuiltIn,
        );
    if (ok) {
      await _openRoomLobby();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PlayerProfile>(playerProfileProvider, (previous, next) {
      if (_cloudUrlCtrl.text.trim().isEmpty && next.cloudServerUrl.isNotEmpty) {
        _cloudUrlCtrl.text = next.cloudServerUrl;
      }
      if (!_userSelectedTab && next.preferredMultiplayerTab != _tab) {
        _selectTab(next.preferredMultiplayerTab, persist: false);
      }
    });
    final profile = ref.watch(playerProfileProvider);
    final mp = ref.watch(multiplayerControllerProvider);

    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children: [
                // 1. Top Command Header Bar
                Row(
                  children: [
                    EndfieldButton(
                      label: '返回',
                      icon: Icons.arrow_back,
                      compact: true,
                      backgroundColor: EndfieldColors.dialDark,
                      foregroundColor: Colors.white,
                      onPressed: () {
                        _playClick();
                        unawaited(
                          ref
                              .read(multiplayerControllerProvider.notifier)
                              .stopLanScan(),
                        );
                        Navigator.of(context).pop();
                      },
                    ),
                    const SizedBox(width: 10),
                    const YhDiagonalStripes(width: 20, height: 10),
                    const SizedBox(width: 8),
                    const Text(
                      '联机对战 // MULTIPLAYER LINK',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.ink,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _showNicknameDialog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(
                            color: EndfieldColors.ink,
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.badge_outlined,
                              size: 13,
                              color: EndfieldColors.ink,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '代号：${profile.nickname}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.edit,
                              size: 11,
                              color: EndfieldColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Optional Error Strip
                if (mp.errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0F0),
                      border: Border.all(color: EndfieldColors.magenta),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 14,
                          color: EndfieldColors.magenta,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            mp.errorMessage!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: EndfieldColors.magenta,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => ref
                              .read(multiplayerControllerProvider.notifier)
                              .clearError(),
                          child: const Icon(
                            Icons.close,
                            size: 14,
                            color: EndfieldColors.magenta,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // 2. Main Split Body: Left Mode Rail + Right Action Surface
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Left Mode Rail
                      SizedBox(
                        width: 204,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _ModeTabCard(
                              code: '01 // LAN',
                              title: '局域网对战',
                              subtitle: '同 Wi-Fi / 热点 · 零服务器一键开房',
                              accent: EndfieldColors.yellow,
                              selected: _tab == MultiplayerEntryTab.lan,
                              onTap: () {
                                _playClick();
                                _selectTab(
                                  MultiplayerEntryTab.lan,
                                  persist: true,
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            _ModeTabCard(
                              code: '02 // CLOUD',
                              title: '好友异地开房',
                              subtitle: '6 位房间码 · 公网自建 Dart 服务',
                              accent: EndfieldColors.cyan,
                              selected: _tab == MultiplayerEntryTab.cloud,
                              onTap: () {
                                _playClick();
                                _selectTab(
                                  MultiplayerEntryTab.cloud,
                                  persist: true,
                                );
                              },
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border.all(
                                  color: EndfieldColors.border,
                                ),
                              ),
                              child: const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ROOM PROTOCOL',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.textMuted,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    '• 固定 4 席，不足自动补 AI\n• 断线保留席位可重连，不启用 AI 托管\n• 淘汰可留桌观战，局终支持原房续战',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: EndfieldColors.textSecondary,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Right Active Mode Panel
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: EndfieldColors.ink,
                              width: 1.3,
                            ),
                          ),
                          child: _tab == MultiplayerEntryTab.lan
                              ? _buildLanPanel(mp)
                              : _buildCloudPanel(mp, profile),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLanPanel(MultiplayerSessionState mp) {
    final rooms = mp.discoveredLanRooms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header strip
        Container(
          color: EndfieldColors.dialDark,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              const Icon(
                Icons.wifi_tethering,
                size: 15,
                color: EndfieldColors.yellow,
              ),
              const SizedBox(width: 7),
              const Text(
                '局域网房间扫描 // LOCAL AREA NETWORK',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              EndfieldButton(
                label: mp.isBusy ? '启动中...' : '创建局域网房间',
                icon: Icons.add_box_outlined,
                compact: true,
                onPressed: mp.isBusy ? null : _onHostLan,
              ),
            ],
          ),
        ),

        // Discovered LAN room list
        Expanded(
          child: rooms.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.radar,
                        size: 28,
                        color: EndfieldColors.textMuted,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        mp.isScanningLan
                            ? '正在自动搜索同 Wi-Fi / 热点下的房间…'
                            : '暂未发现局域网房间（可点右上角建房或下方输入 IP 直连）',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: EndfieldColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: rooms.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final b = rooms[idx];
                    final isLobby = b.phase == RoomPhase.lobby;
                    final canJoinLobby =
                        isLobby && b.humanCount < b.maxSeats && !mp.isBusy;
                    final canAttemptReconnect = !isLobby && !mp.isBusy;
                    final buttonEnabled = canJoinLobby || canAttemptReconnect;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: EndfieldColors.bgPanelLight,
                        border: Border.all(color: EndfieldColors.ink),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            color: EndfieldColors.yellow,
                            child: Text(
                              b.roomCode,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${b.hostName} 的房间',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                                Text(
                                  '${b.endpointDisplay} · ${b.humanCount}/${b.maxSeats} 真人 · '
                                  '${isLobby ? '等待中' : '对局中（断线成员可重连）'}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: EndfieldColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          EndfieldButton(
                            label: isLobby
                                ? (b.humanCount < b.maxSeats ? '加入房间' : '已满')
                                : '重连入局',
                            compact: true,
                            backgroundColor: isLobby
                                ? EndfieldColors.yellow
                                : EndfieldColors.dialDark,
                            foregroundColor: isLobby
                                ? EndfieldColors.ink
                                : Colors.white,
                            onPressed: buttonEnabled
                                ? () => _onJoinLanBeacon(b)
                                : null,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),

        // Bottom Manual IP:Port Fallback Bar
        Container(
          color: EndfieldColors.bgSubtle,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              const Text(
                '手输直连：',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: TextField(
                    controller: _lanAddressCtrl,
                    style: const TextStyle(fontSize: 11.5),
                    decoration: const InputDecoration(
                      hintText: '如 192.168.1.8:41236（UDP 受限时使用）',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              EndfieldButton(
                label: 'IP 加入',
                compact: true,
                backgroundColor: EndfieldColors.dialDark,
                foregroundColor: Colors.white,
                onPressed: mp.isBusy ? null : _onJoinLanManual,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCloudPanel(MultiplayerSessionState mp, PlayerProfile profile) {
    final hasBuiltIn = profile.hasBuiltInCloudServer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: EndfieldColors.dialDark,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: const Row(
            children: [
              Icon(Icons.public, size: 15, color: EndfieldColors.cyan),
              SizedBox(width: 7),
              Text(
                '好友异地开房 // CLOUD ROOM SERVER',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      '服务端地址 // SERVER ENDPOINT',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    if (hasBuiltIn)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4EA),
                          border: Border.all(
                            color: const Color(0xFF1E8E3E),
                            width: 1,
                          ),
                        ),
                        child: const Text(
                          '已内置默认服 · 留空直连',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF137333),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _cloudUrlCtrl,
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      hintText: hasBuiltIn
                          ? '留空默认连接内置联机服（也可填入自定义 wss:// 地址）'
                          : 'wss://your-domain.com 或 ws://服务器IP:8080',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      filled: true,
                      fillColor: EndfieldColors.bgPanelLight,
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Create Room Card
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: EndfieldColors.bgPanelLight,
                          border: Border.all(color: EndfieldColors.ink),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              '01 // 创建房间',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              '生成 6 位房间码发给好友，支持 2～4 人 + AI 补位。',
                              style: TextStyle(
                                fontSize: 11,
                                color: EndfieldColors.textBody,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 12),
                            EndfieldButton(
                              label: mp.isBusy ? '连接中...' : '创建好友房间',
                              icon: Icons.add_circle_outline,
                              compact: true,
                              onPressed: mp.isBusy ? null : _onCreateCloudRoom,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Join by Room Code Card
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: EndfieldColors.bgPanelLight,
                          border: Border.all(color: EndfieldColors.ink),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              '02 // 输入房间码加入',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 36,
                              child: TextField(
                                controller: _roomCodeCtrl,
                                textCapitalization:
                                    TextCapitalization.characters,
                                maxLength: 6,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 3.0,
                                ),
                                decoration: const InputDecoration(
                                  counterText: '',
                                  hintText: '6 位房间码',
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            EndfieldButton(
                              label: mp.isBusy ? '加入中...' : '加入房间',
                              icon: Icons.login,
                              compact: true,
                              backgroundColor: EndfieldColors.dialDark,
                              foregroundColor: Colors.white,
                              onPressed: mp.isBusy ? null : _onJoinCloudRoom,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ModeTabCard extends StatelessWidget {
  const _ModeTabCard({
    required this.code,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final String title;
  final String subtitle;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? EndfieldColors.dialDark : Colors.white,
          border: Border.all(
            color: selected ? EndfieldColors.ink : EndfieldColors.borderBright,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 36,
              color: selected ? accent : EndfieldColors.border,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    code,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: selected ? accent : EndfieldColors.textMuted,
                    ),
                  ),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: selected ? Colors.white : EndfieldColors.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: selected
                          ? EndfieldColors.dialMuted
                          : EndfieldColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dedicated stateful dialog so [TextEditingController] is disposed strictly
/// after the dialog exit route animation completes (avoiding `_dependents.isEmpty`).
class _NicknameEditDialog extends StatefulWidget {
  const _NicknameEditDialog({required this.initialNickname});

  final String initialNickname;

  @override
  State<_NicknameEditDialog> createState() => _NicknameEditDialogState();
}

class _NicknameEditDialogState extends State<_NicknameEditDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNickname);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Container(
          color: EndfieldColors.bgPanelLight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: const Text(
                  '修改联机代号 // CALLSIGN',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _controller,
                      maxLength: 12,
                      autofocus: true,
                      onSubmitted: (val) =>
                          Navigator.of(context).pop(val.trim()),
                      decoration: const InputDecoration(
                        hintText: '输入你的显示昵称',
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        EndfieldButton(
                          label: '取消',
                          compact: true,
                          backgroundColor: Colors.white,
                          foregroundColor: EndfieldColors.ink,
                          borderColor: EndfieldColors.borderBright,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 8),
                        EndfieldButton(
                          label: '保存',
                          compact: true,
                          onPressed: () =>
                              Navigator.of(context)
                                  .pop(_controller.text.trim()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
