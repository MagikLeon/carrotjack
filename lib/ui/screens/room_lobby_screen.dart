import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../engine/config/game_balance_config.dart';
import '../../engine/models/player_model.dart';
import '../../multiplayer/models/room_models.dart';
import '../../state/match_controller.dart';
import '../../state/multiplayer_controller.dart';
import '../theme/endfield_theme.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/preset_option_row.dart';
import '../widgets/tabletop_board.dart';
import 'match_screen.dart';

/// 4-seat YHMX multiplayer room lobby shared by LAN & Cloud friend rooms.
class RoomLobbyScreen extends ConsumerStatefulWidget {
  const RoomLobbyScreen({super.key});

  @override
  ConsumerState<RoomLobbyScreen> createState() => _RoomLobbyScreenState();
}

class _RoomLobbyScreenState extends ConsumerState<RoomLobbyScreen> {
  bool _inMatchRoute = false;
  bool _hasPopped = false;

  void _popLobbyOnce() {
    if (_hasPopped || !mounted) return;
    _hasPopped = true;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _playClick() {
    SoundService.instance.play(
      GameSfx.uiClick,
      enabled: ref.read(appSettingsProvider).sfxEnabled,
    );
  }

  Future<void> _copyText(String value, String label) async {
    _playClick();
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制$label：$value'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmLeave(MultiplayerSessionState mp) async {
    _playClick();
    if (mp.isLanHost) {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: const Color(0xC410181F),
        builder: (ctx) => Dialog(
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
                      vertical: 10,
                    ),
                    child: const Text(
                      '关闭局域网房间？',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '你是当前局域网主机，退出后将关闭本房间并断开所有已连接队友。',
                          style: TextStyle(
                            fontSize: 12,
                            color: EndfieldColors.textBody,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            EndfieldButton(
                              label: '留在大厅',
                              compact: true,
                              backgroundColor: Colors.white,
                              foregroundColor: EndfieldColors.ink,
                              borderColor: EndfieldColors.borderBright,
                              onPressed: () => Navigator.of(ctx).pop(false),
                            ),
                            const SizedBox(width: 8),
                            EndfieldButton(
                              label: '确认关闭',
                              compact: true,
                              backgroundColor: EndfieldColors.magenta,
                              foregroundColor: Colors.white,
                              onPressed: () => Navigator.of(ctx).pop(true),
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
        ),
      );
      if (confirmed != true) return;
    }

    await ref.read(multiplayerControllerProvider.notifier).leaveAndDisconnect();
    _popLobbyOnce();
  }

  void _enterMatchScreen() {
    if (_inMatchRoute || !mounted) return;
    _inMatchRoute = true;
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const ConnectionOverlay(child: MatchScreen()),
          ),
        )
        .then((_) {
          _inMatchRoute = false;
          if (mounted && ref.read(multiplayerControllerProvider).room == null) {
            _popLobbyOnce();
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    final mp = ref.watch(multiplayerControllerProvider);
    final mpCtrl = ref.read(multiplayerControllerProvider.notifier);
    final room = mp.room;

    ref.listen<MultiplayerSessionState>(multiplayerControllerProvider, (
      prev,
      next,
    ) {
      if (!mounted) return;
      if (next.room == null && prev?.room != null && !_inMatchRoute) {
        _popLobbyOnce();
        return;
      }
      if (next.room?.phase == RoomPhase.inMatch && !_inMatchRoute) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _enterMatchScreen();
        });
      }
    });

    if (room == null) {
      return Scaffold(
        body: EndfieldGridBackground(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '正在同步房间信息…',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: EndfieldColors.ink,
                  ),
                ),
                const SizedBox(height: 12),
                EndfieldButton(
                  label: '返回',
                  compact: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isHost = mp.isHost;
    final localSeat = mp.localSeat;
    final canStart = isHost && room.allNonHostHumansReady;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_confirmLeave(mp));
        }
      },
      child: Scaffold(
        body: EndfieldGridBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                children: [
                  // 1. Top Room Code & Host Endpoint Strip
                  Row(
                    children: [
                      EndfieldButton(
                        label: mp.isLanHost ? '关闭房间' : '退出房间',
                        icon: Icons.logout,
                        compact: true,
                        backgroundColor: EndfieldColors.dialDark,
                        foregroundColor: Colors.white,
                        onPressed: () => _confirmLeave(mp),
                      ),
                      const SizedBox(width: 10),
                      const YhDiagonalStripes(width: 18, height: 10),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          mp.mode == MultiplayerMode.cloud
                              ? '好友房间 // CLOUD LOBBY'
                              : '局域网房间 // LAN LOBBY',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (mp.lanHostAddress != null) ...[
                        GestureDetector(
                          onTap: () => _copyText(mp.lanHostAddress!, '局域网地址'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: EndfieldColors.ink),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lan,
                                  size: 13,
                                  color: EndfieldColors.cyanInk,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  mp.lanHostAddress!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.copy,
                                  size: 11,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      GestureDetector(
                        onTap: () => _copyText(room.roomCode, '房间码'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: EndfieldColors.yellow,
                            border: Border.all(
                              color: EndfieldColors.ink,
                              width: 1.3,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                '房间码 ',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                              Text(
                                room.roomCode,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.0,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.copy,
                                size: 12,
                                color: EndfieldColors.ink,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 2. Main Split Body: Left 2x2 Seat Grid + Right Rule Config Panel
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left: 4-Seat Station Grid (matches TabletopBoard 00/01/02/03)
                        Expanded(
                          flex: 58,
                          child: Column(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _LobbySeatCard(
                                        seat: room.seats[0],
                                        isLocal:
                                            room.seats[0].playerId ==
                                            mp.localPlayerId,
                                        canKick:
                                            isHost &&
                                            room.seats[0].isHuman &&
                                            !room.seats[0].isHost,
                                        aiDifficulty: room.config.aiDifficulty,
                                        onKick: () => mpCtrl.kickSeat(0),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _LobbySeatCard(
                                        seat: room.seats[1],
                                        isLocal:
                                            room.seats[1].playerId ==
                                            mp.localPlayerId,
                                        canKick:
                                            isHost &&
                                            room.seats[1].isHuman &&
                                            !room.seats[1].isHost,
                                        aiDifficulty: room.config.aiDifficulty,
                                        onKick: () => mpCtrl.kickSeat(1),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _LobbySeatCard(
                                        seat: room.seats[2],
                                        isLocal:
                                            room.seats[2].playerId ==
                                            mp.localPlayerId,
                                        canKick:
                                            isHost &&
                                            room.seats[2].isHuman &&
                                            !room.seats[2].isHost,
                                        aiDifficulty: room.config.aiDifficulty,
                                        onKick: () => mpCtrl.kickSeat(2),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _LobbySeatCard(
                                        seat: room.seats[3],
                                        isLocal:
                                            room.seats[3].playerId ==
                                            mp.localPlayerId,
                                        canKick:
                                            isHost &&
                                            room.seats[3].isHuman &&
                                            !room.seats[3].isHost,
                                        aiDifficulty: room.config.aiDifficulty,
                                        onKick: () => mpCtrl.kickSeat(3),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Right: Room Config & Start/Ready CTA
                        Expanded(
                          flex: 42,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(
                                color: EndfieldColors.ink,
                                width: 1.3,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  color: EndfieldColors.dialDark,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      const Text(
                                        '房间规则 // CONFIG',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        isHost ? '房主可调' : '仅房主可调',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: EndfieldColors.dialMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 4,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        PresetOptionRow<MatchFormat>(
                                          title: '赛制模式',
                                          values: MatchFormat.values,
                                          selected: room.config.matchFormat,
                                          labelOf: (format) => format.label,
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          description: room
                                              .config
                                              .matchFormat
                                              .description,
                                          onSelected: (format) {
                                            _playClick();
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                matchFormat: format,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 4),
                                        PresetOptionRow<CardPoolMode>(
                                          title: '卡池模式',
                                          values: CardPoolMode.values,
                                          selected: room.config.cardPoolMode,
                                          labelOf: (mode) => mode.label,
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          description: room
                                              .config
                                              .cardPoolMode
                                              .description,
                                          onSelected: (mode) {
                                            _playClick();
                                            final poolChanged =
                                                mode !=
                                                room.config.cardPoolMode;
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                cardPoolMode: mode,
                                                enableRoundModifiers:
                                                    poolChanged
                                                    ? mode ==
                                                          CardPoolMode.reverie
                                                    : room
                                                          .config
                                                          .enableRoundModifiers,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 4),
                                        PresetOptionRow<bool>(
                                          key: const Key(
                                            'lobby_round_modifiers_row',
                                          ),
                                          title: '牌局异变',
                                          values: const [false, true],
                                          selected:
                                              room.config.enableRoundModifiers,
                                          labelOf: (enabled) =>
                                              enabled ? '开启' : '关闭',
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          description:
                                              room.config.enableRoundModifiers
                                              ? '第 2 轮起触发异变（积分 3 次 / 生存间隔 1～2 轮）'
                                              : '关闭异变（切至狂想自动开启，房主可独立覆写）',
                                          onSelected: (enabled) {
                                            _playClick();
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                enableRoundModifiers: enabled,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 4),
                                        PresetOptionRow<AiDifficulty>(
                                          title: 'AI 补位难度',
                                          values: AiDifficulty.values,
                                          selected: room.config.aiDifficulty,
                                          labelOf: (d) => d.label,
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          onSelected: (d) {
                                            _playClick();
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                aiDifficulty: d,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 4),
                                        PresetOptionRow<TurnTimerPreset>(
                                          title: '回合倒计时档位',
                                          values: TurnTimerPreset.values,
                                          selected: room.config.timerPreset,
                                          labelOf: (p) => p.label,
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          description: room
                                              .config
                                              .timerPreset
                                              .description,
                                          onSelected: (p) {
                                            _playClick();
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                timerPreset: p,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 4),
                                        PresetOptionRow<AnimationSpeed>(
                                          title: '对局动画速率',
                                          values: AnimationSpeed.values,
                                          selected: room.config.animationSpeed,
                                          labelOf: (sp) => sp.label,
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          description:
                                              '${room.config.animationSpeed.description} · 全桌发牌与结算统一同步',
                                          onSelected: (sp) {
                                            _playClick();
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                animationSpeed: sp,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 4),
                                        PresetOptionRow<ArchetypeBoostPreset>(
                                          title: '商店体系偏好',
                                          values: ArchetypeBoostPreset.values,
                                          selected:
                                              room.config.archetypeBoostPreset,
                                          labelOf: (preset) => preset.label,
                                          enabled: isHost,
                                          style: PresetOptionStyle.lobby,
                                          description: room
                                              .config
                                              .archetypeBoostPreset
                                              .description,
                                          onSelected: (preset) {
                                            _playClick();
                                            mpCtrl.updateRoomConfig(
                                              room.config.copyWith(
                                                archetypeBoostPreset: preset,
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Container(
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      top: BorderSide(
                                        color: EndfieldColors.border,
                                      ),
                                    ),
                                  ),
                                  padding: const EdgeInsets.fromLTRB(
                                    11,
                                    6,
                                    11,
                                    7,
                                  ),
                                  child: isHost
                                      ? EndfieldButton(
                                          label: canStart
                                              ? '开始 4 人对局'
                                              : '等待好友准备...',
                                          sublabel:
                                              '当前 ${room.humanCount} 名真人 + ${4 - room.humanCount} 位 AI',
                                          icon: Icons.play_arrow_rounded,
                                          onPressed: canStart
                                              ? () {
                                                  _playClick();
                                                  mpCtrl.startMatch();
                                                }
                                              : null,
                                        )
                                      : EndfieldButton(
                                          label: (localSeat?.ready ?? false)
                                              ? '取消准备'
                                              : '准备就绪',
                                          sublabel: (localSeat?.ready ?? false)
                                              ? '已准备，等待房主开始'
                                              : '点击后房主即可开启对局',
                                          icon: (localSeat?.ready ?? false)
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked,
                                          backgroundColor:
                                              (localSeat?.ready ?? false)
                                              ? EndfieldColors.dialDark
                                              : EndfieldColors.yellow,
                                          foregroundColor:
                                              (localSeat?.ready ?? false)
                                              ? Colors.white
                                              : EndfieldColors.ink,
                                          onPressed: () {
                                            _playClick();
                                            mpCtrl.setReady(
                                              !(localSeat?.ready ?? false),
                                            );
                                          },
                                        ),
                                ),
                              ],
                            ),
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
      ),
    );
  }
}

class _LobbySeatCard extends StatelessWidget {
  const _LobbySeatCard({
    required this.seat,
    required this.isLocal,
    required this.canKick,
    required this.aiDifficulty,
    required this.onKick,
  });

  final RoomSeat seat;
  final bool isLocal;
  final bool canKick;
  final AiDifficulty aiDifficulty;
  final VoidCallback onKick;

  @override
  Widget build(BuildContext context) {
    final meta = TabletopBoard.stationMeta[seat.seatIndex % 4];
    final isHuman = seat.isHuman;

    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: isLocal
            ? const Color(0xFFFFFCE6)
            : (isHuman ? Colors.white : EndfieldColors.bgPanelLight),
        border: Border.all(
          color: isLocal || seat.isHost
              ? EndfieldColors.ink
              : EndfieldColors.borderBright,
          width: isLocal ? 1.5 : 1.0,
        ),
      ),
      child: Stack(
        children: [
          // Faint industrial blueprint station watermark filling empty mid-right space
          Positioned(
            right: 8,
            bottom: -6,
            child: IgnorePointer(
              child: Text(
                meta.$1,
                style: TextStyle(
                  fontSize: 54,
                  fontWeight: FontWeight.w900,
                  height: 0.92,
                  color: EndfieldColors.ink.withValues(alpha: 0.055),
                  letterSpacing: -2.0,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: meta.$2,
                        border: Border.all(
                          color: EndfieldColors.ink,
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        '${meta.$1} 号位',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: EndfieldColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (seat.isHost)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        color: EndfieldColors.dialDark,
                        child: const Text(
                          'HOST',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.yellow,
                          ),
                        ),
                      )
                    else if (!isHuman)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        color: EndfieldColors.bgSubtle,
                        child: const Text(
                          'AI 补位',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.textSecondary,
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (canKick)
                      GestureDetector(
                        onTap: onKick,
                        child: const Padding(
                          padding: EdgeInsets.all(2),
                          child: Icon(
                            Icons.person_remove_outlined,
                            size: 15,
                            color: EndfieldColors.magenta,
                          ),
                        ),
                      ),
                  ],
                ),
                // Vertically centered identity anchor strip filling mid-card space evenly
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isHuman
                                ? EndfieldColors.dialDark
                                : EndfieldColors.bgSubtle,
                            border: Border.all(
                              color: isHuman
                                  ? EndfieldColors.ink
                                  : EndfieldColors.borderBright,
                            ),
                          ),
                          child: Icon(
                            isHuman ? Icons.person : Icons.memory,
                            size: 16,
                            color: isHuman
                                ? EndfieldColors.yellow
                                : EndfieldColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                seat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                  height: 1.15,
                                ),
                              ),
                              Text(
                                isHuman
                                    ? (seat.isHost
                                          ? '房间主持 · 在线联机'
                                          : '真人席位 · 在线联机')
                                    : aiDifficulty.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  color: EndfieldColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    if (isHuman) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        color: seat.presence == SeatPresence.offline
                            ? EndfieldColors.magenta.withValues(alpha: 0.16)
                            : (seat.ready
                                  ? EndfieldColors.emerald.withValues(
                                      alpha: 0.16,
                                    )
                                  : EndfieldColors.bgSubtle),
                        child: Text(
                          seat.presence == SeatPresence.offline
                              ? '离线'
                              : (seat.isHost
                                    ? '房主已就绪'
                                    : (seat.ready ? '已准备' : '未准备')),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: seat.presence == SeatPresence.offline
                                ? EndfieldColors.magenta
                                : (seat.ready
                                      ? EndfieldColors.emerald
                                      : EndfieldColors.textSecondary),
                          ),
                        ),
                      ),
                      if (isLocal) ...[
                        const SizedBox(width: 6),
                        const Text(
                          '(你)',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: EndfieldColors.textSecondary,
                          ),
                        ),
                      ],
                    ] else
                      Text(
                        '自动补位 · ${aiDifficulty.label} AI',
                        style: const TextStyle(
                          fontSize: 10,
                          color: EndfieldColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
