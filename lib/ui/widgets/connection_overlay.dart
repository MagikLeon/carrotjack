import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../multiplayer/client/mp_client.dart';
import '../../multiplayer/models/room_models.dart';
import '../../state/match_controller.dart';
import '../../state/multiplayer_controller.dart';
import '../theme/endfield_theme.dart';

/// Outer transport-aware wrapper around [MatchScreen].
///
/// Keeps [MatchScreen] 100% free of online/offline branching:
/// - In single-player, [connectionStatusProvider] is always [ConnectionStatus.connected]
///   so this widget renders [child] with zero extra layers.
/// - In multiplayer, overlays a YHMX reconnect banner if the socket drops, and
///   automatically pops back to the room lobby when the host triggers a rematch.
class ConnectionOverlay extends ConsumerStatefulWidget {
  const ConnectionOverlay({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ConnectionOverlay> createState() => _ConnectionOverlayState();
}

class _ConnectionOverlayState extends ConsumerState<ConnectionOverlay> {
  bool _poppedForLobby = false;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(connectionStatusProvider);
    final mp = ref.watch(multiplayerControllerProvider);

    ref.listen<MultiplayerSessionState>(multiplayerControllerProvider, (
      prev,
      next,
    ) {
      if (_poppedForLobby || !mounted) return;
      final returnedToLobby =
          prev?.room?.phase != RoomPhase.lobby &&
          next.room?.phase == RoomPhase.lobby;
      final leftSession = (prev?.isInSession ?? false) && !next.isInSession;
      if (returnedToLobby || leftSession) {
        _poppedForLobby = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        });
      }
    });

    if (status == ConnectionStatus.connected) {
      return widget.child;
    }

    final isReconnecting =
        status == ConnectionStatus.reconnecting ||
        status == ConnectionStatus.connecting;

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: Container(
            color: const Color(0xB810181F),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Container(
                decoration: BoxDecoration(
                  color: EndfieldColors.bgPanelLight,
                  border: Border.all(color: EndfieldColors.ink, width: 1.4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x52050812),
                      blurRadius: 36,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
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
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 16,
                            color: isReconnecting
                                ? EndfieldColors.yellow
                                : EndfieldColors.magenta,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isReconnecting
                                ? '链路波动 // RECONNECTING'
                                : '连接中断 // LINK LOST',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isReconnecting
                                ? '正在尝试重新连接房间并拉取最新牌桌状态…\n你的席位与金币会被安全保留（不会启用 AI 托管）。'
                                : (mp.errorMessage ??
                                      '与房间的网络连接已断开，可点击立即重连恢复对局。'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: EndfieldColors.textBody,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              EndfieldButton(
                                label: '退出对局',
                                compact: true,
                                backgroundColor: Colors.white,
                                foregroundColor: EndfieldColors.ink,
                                borderColor: EndfieldColors.borderBright,
                                onPressed: () {
                                  ref
                                      .read(matchControllerProvider.notifier)
                                      .quitMatch();
                                  unawaited(
                                    ref
                                        .read(
                                          multiplayerControllerProvider
                                              .notifier,
                                        )
                                        .leaveAndDisconnect(),
                                  );
                                  if (Navigator.of(context).canPop()) {
                                    Navigator.of(context).pop();
                                  }
                                },
                              ),
                              const SizedBox(width: 8),
                              EndfieldButton(
                                label: '立即重连',
                                icon: Icons.refresh,
                                compact: true,
                                onPressed: () {
                                  unawaited(
                                    ref
                                        .read(
                                          multiplayerControllerProvider
                                              .notifier,
                                        )
                                        .triggerManualReconnect(),
                                  );
                                },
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
        ),
      ],
    );
  }
}
