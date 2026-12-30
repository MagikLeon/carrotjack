import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/rules/points_standings.dart';
import '../../engine/rules/score_calculator.dart';
import '../theme/endfield_theme.dart';
import 'blessing_badge.dart';
import 'playing_card_widget.dart';
import 'wushu_icon.dart';

enum PlayerInfoTab { blessings, hand, deck }

void showPlayerInfoDialog(
  BuildContext context, {
  required PlayerState player,
  required GameState gameState,
  PlayerInfoTab initialTab = PlayerInfoTab.blessings,
  String? localPlayerId,
}) {
  showDialog<void>(
    context: context,
    barrierColor: const Color(0xC410181F),
    builder: (ctx) => _PlayerInfoDialog(
      player: player,
      gameState: gameState,
      initialTab: initialTab,
      localPlayerId: localPlayerId,
    ),
  );
}

class _PlayerInfoDialog extends StatefulWidget {
  const _PlayerInfoDialog({
    required this.player,
    required this.gameState,
    required this.initialTab,
    this.localPlayerId,
  });

  final PlayerState player;
  final GameState gameState;
  final PlayerInfoTab initialTab;
  final String? localPlayerId;

  @override
  State<_PlayerInfoDialog> createState() => _PlayerInfoDialogState();
}

class _PlayerInfoDialogState extends State<_PlayerInfoDialog> {
  late PlayerInfoTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final state = widget.gameState;
    final limit = p.pointLimit(state.config.defaultPointLimit);
    final spadeBonus = ScoreCalculator.spadeBonusForModifier(
      state.activeRoundModifier,
    );
    final score = ScoreCalculator.evaluate(
      hand: p.hand,
      pointLimit: limit,
      pointAdjustment: p.roundPointAdjustment,
      sevenTransgressionCount: p.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonus,
    );
    final resolvedLocalId =
        widget.localPlayerId ??
        state.players
            .where((x) => x.seatType == SeatType.human)
            .map((x) => x.id)
            .firstOrNull;
    final isLocalSelf = resolvedLocalId != null
        ? p.id == resolvedLocalId
        : p.seatType == SeatType.human;
    final isBlindOpponent = resolvedLocalId != null
        ? state.isPlayerBlindHiddenFor(p.id, resolvedLocalId)
        : (state.isBlindBoxActive && !isLocalSelf);
    final isHumanSeat = p.seatType == SeatType.human;
    final isStarter = state.startingPlayerIndex == p.seatIndex;
    final isPointsFormat = state.config.isPointsFormat;
    final livePointsStandings = isPointsFormat
        ? PointsStandingsCalculator.rankLiveStandings(state)
        : null;
    final liveRank = livePointsStandings?.rankOf(p.id) ?? 1;
    final isPointsLeader = livePointsStandings?.isLeader(p.id) ?? false;

    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final s = isTablet
        ? math.min(screen.width / 860.0, screen.height / 460.0).clamp(1.0, 1.24)
        : 1.0;
    final dialogMaxW = isTablet
        ? (screen.width * 0.86).clamp(840.0, 1100.0)
        : 840.0;
    final dialogMaxH = isTablet
        ? (screen.height * 0.78).clamp(390.0, 620.0)
        : 390.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogMaxW,
          maxHeight: dialogMaxH,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: EndfieldColors.bgPanelLight,
            boxShadow: [
              BoxShadow(
                color: Color(0x4A050812),
                blurRadius: 48,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            children: [
              // Top Dark Header Bar
              Container(
                color: EndfieldColors.dialDark,
                padding: EdgeInsets.symmetric(
                  horizontal: 14 * s,
                  vertical: 8 * s,
                ),
                child: Row(
                  children: [
                    YhDiagonalStripes(
                      width: 20 * s,
                      height: 9 * s,
                      color: EndfieldColors.yellow,
                    ),
                    SizedBox(width: 8 * s),
                    Text(
                      '玩家信息 // PLAYER DOSSIER',
                      style: TextStyle(
                        fontSize: 13 * s,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.close, size: 18, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),

              // Main Split Body: Left Profile Sidebar + Right Tabbed Area
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left Player Profile Card (mirrors Fig 1 & Fig 2 sidebar)
                    SizedBox(
                      width: (202 * s).clamp(202.0, 256.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isLocalSelf
                              ? const Color(0xFFEBF9FC)
                              : const Color(0xFFEEEFEA),
                          border: const Border(
                            right: BorderSide(
                              color: EndfieldColors.ink,
                              width: 1.4,
                            ),
                          ),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Player Identity Header
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              color: EndfieldColors.dialDark,
                              child: Row(
                                children: [
                                  if (isStarter) ...[
                                    const Icon(
                                      Icons.flag,
                                      size: 12,
                                      color: EndfieldColors.yellow,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Expanded(
                                    child: Text(
                                      p.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    color: isLocalSelf
                                        ? EndfieldColors.yellow
                                        : (isHumanSeat
                                              ? EndfieldColors.emerald
                                              : EndfieldColors.cyan),
                                    child: Text(
                                      isLocalSelf
                                          ? 'SELF'
                                          : (isHumanSeat ? 'PLAYER' : 'AI'),
                                      style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),

                            // HP / Carrot Points & Gold Grid
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: isPointsFormat
                                      ? _sidebarMetric(
                                          label: '萝卜积分',
                                          value: '${p.carrotPoints}',
                                          valueColor: EndfieldColors.ink,
                                          leadingIcon: const CarrotPointIcon(
                                            size: 14,
                                          ),
                                          extraWidget: Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 1.5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: isPointsLeader
                                                        ? EndfieldColors.yellow
                                                        : EndfieldColors
                                                              .bgSubtle,
                                                    border: isPointsLeader
                                                        ? Border.all(
                                                            color:
                                                                EndfieldColors
                                                                    .ink,
                                                            width: 0.9,
                                                          )
                                                        : null,
                                                  ),
                                                  child: Text(
                                                    isPointsLeader
                                                        ? '#$liveRank 领先'
                                                        : '#$liveRank',
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: isPointsLeader
                                                          ? EndfieldColors.ink
                                                          : EndfieldColors
                                                                .textSecondary,
                                                      height: 1.05,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      : _sidebarMetric(
                                          label: '萝卜点',
                                          value:
                                              '${p.hp}/${state.config.maxHp}',
                                          valueColor: EndfieldColors.ink,
                                          extraWidget: Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            child: Row(
                                              children: [
                                                for (
                                                  int i = 0;
                                                  i < state.config.maxHp;
                                                  i++
                                                )
                                                  Expanded(
                                                    child: Container(
                                                      height: 8,
                                                      margin:
                                                          const EdgeInsets.only(
                                                            right: 1.5,
                                                          ),
                                                      color: i < p.hp
                                                          ? EndfieldColors
                                                                .magenta
                                                          : const Color(
                                                              0xFFCCD2D4,
                                                            ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  flex: 2,
                                  child: _sidebarMetric(
                                    label: '巫术金块',
                                    value: '${p.gold}',
                                    valueColor: EndfieldColors.gold,
                                    icon: Icons.monetization_on,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Current Points & Extra Points Grid
                            Row(
                              children: [
                                Expanded(
                                  child: _sidebarMetric(
                                    label: '当前点数',
                                    value: p.busted
                                        ? '爆牌'
                                        : (isBlindOpponent
                                              ? '??'
                                              : '${score.currentPoints}'),
                                    valueColor: p.busted
                                        ? EndfieldColors.magenta
                                        : (isBlindOpponent
                                              ? EndfieldColors.textSecondary
                                              : EndfieldColors.ink),
                                    subValue: '/ $limit 上限',
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _sidebarMetric(
                                    label: '额外点数',
                                    value: isBlindOpponent
                                        ? '??'
                                        : (p.totalExtraPoints > 0
                                              ? '+${p.totalExtraPoints}'
                                              : '0'),
                                    valueColor: isBlindOpponent
                                        ? EndfieldColors.textMuted
                                        : (p.totalExtraPoints > 0
                                              ? EndfieldColors.emerald
                                              : EndfieldColors.textMuted),
                                    subValue: isBlindOpponent
                                        ? '盲盒隐藏'
                                        : '不计入爆牌',
                                  ),
                                ),
                              ],
                            ),

                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.7),
                                border: const Border(
                                  left: BorderSide(
                                    color: EndfieldColors.ink,
                                    width: 3,
                                  ),
                                ),
                              ),
                              child: const Text(
                                '结算时若没有爆牌，则结算点数 = 当前点数 + 额外点数',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: EndfieldColors.textBody,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Right Tabbed Content Area
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 3 Tabs Bar (巫术祝福 / 手牌 / 牌库)
                            Row(
                              children: [
                                _tabButton(
                                  tab: PlayerInfoTab.blessings,
                                  icon: Icons.auto_awesome,
                                  label: '巫术祝福',
                                ),
                                const SizedBox(width: 6),
                                _tabButton(
                                  tab: PlayerInfoTab.hand,
                                  icon: Icons.back_hand,
                                  label: '手牌 (${p.hand.length})',
                                ),
                                const SizedBox(width: 6),
                                _tabButton(
                                  tab: PlayerInfoTab.deck,
                                  icon: Icons.layers,
                                  label: '牌库',
                                ),
                                const Spacer(),
                                _buildRightCounter(
                                  p,
                                  state,
                                  isBlindOpponent: isBlindOpponent,
                                ),
                              ],
                            ),
                            const Divider(height: 12),

                            // Active Tab Body
                            Expanded(
                              child: switch (_tab) {
                                PlayerInfoTab.blessings => _BlessingsTabView(
                                  player: p,
                                  maxNormal: state.config.maxNormalBlessings,
                                  isLocalSelf: isLocalSelf,
                                ),
                                PlayerInfoTab.hand => _HandTabView(
                                  player: p,
                                  hideFaces: isBlindOpponent,
                                ),
                                PlayerInfoTab.deck => _DeckTabView(
                                  player: p,
                                  isShopOrSettlement:
                                      state.phase == GamePhase.shop ||
                                      state.phase == GamePhase.matchOver,
                                  hideRoundTracking: isBlindOpponent,
                                ),
                              },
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
    );
  }

  Widget _sidebarMetric({
    required String label,
    required String value,
    required Color valueColor,
    String? subValue,
    IconData? icon,
    Widget? leadingIcon,
    Widget? extraWidget,
  }) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: EndfieldColors.borderBright),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: EndfieldColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              if (leadingIcon != null) ...[
                leadingIcon,
                const SizedBox(width: 3),
              ] else if (icon != null) ...[
                Icon(icon, size: 14, color: valueColor),
                const SizedBox(width: 3),
              ],
              Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: valueColor,
                  height: 1.05,
                ),
              ),
            ],
          ),
          if (subValue != null)
            Text(
              subValue,
              style: const TextStyle(
                fontSize: 9.5,
                color: EndfieldColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ?extraWidget,
        ],
      ),
    );
  }

  Widget _tabButton({
    required PlayerInfoTab tab,
    required IconData icon,
    required String label,
  }) {
    final active = _tab == tab;
    return GestureDetector(
      onTap: () => setState(() => _tab = tab),
      child: ChamferPanel(
        cut: 6,
        color: active ? EndfieldColors.yellow : EndfieldColors.bgSubtle,
        borderColor: active ? EndfieldColors.ink : EndfieldColors.border,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: active ? EndfieldColors.ink : EndfieldColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: active
                    ? EndfieldColors.ink
                    : EndfieldColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightCounter(
    PlayerState p,
    GameState state, {
    required bool isBlindOpponent,
  }) {
    switch (_tab) {
      case PlayerInfoTab.blessings:
        final normalCount = p.blessings
            .where((b) => !BlessingCatalog.byId(b.id).isSlotlessExtra)
            .length;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          color: EndfieldColors.dialDark,
          child: Text(
            '常规祝福 $normalCount/${state.config.maxNormalBlessings}',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: EndfieldColors.yellow,
            ),
          ),
        );
      case PlayerInfoTab.hand:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          color: EndfieldColors.dialDark,
          child: Text(
            '手牌上限 ${p.handLimit(state.config.defaultHandLimit)}',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        );
      case PlayerInfoTab.deck:
        final inShop =
            state.phase == GamePhase.shop || state.phase == GamePhase.matchOver;
        final allCount = (inShop || isBlindOpponent)
            ? p.permanentDeck.length
            : _collectRoundDeckCards(p).length;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          color: EndfieldColors.dialDark,
          child: Text(
            (inShop || isBlindOpponent)
                ? '总计 $allCount 张'
                : '总计 $allCount  ·  未抽 ${p.drawPile.length}',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: EndfieldColors.cyan,
            ),
          ),
        );
    }
  }
}

/// Collects all cards belonging to this player (permanent deck + any round temporary cards).
List<PlayingCard> _collectRoundDeckCards(PlayerState p) {
  final byId = <String, PlayingCard>{};
  for (final c in p.permanentDeck) {
    byId[c.id] = c;
  }
  for (final c in p.drawPile) {
    byId.putIfAbsent(c.id, () => c);
  }
  for (final c in p.hand) {
    byId.putIfAbsent(c.id, () => c);
  }
  for (final c in p.discardedThisRound) {
    byId.putIfAbsent(c.id, () => c);
  }
  return byId.values.toList();
}

// ============================================================================
// TAB 1: 巫术祝福 (Fixed 4 normal slots + Slotless Extra section)
// ============================================================================
class _BlessingsTabView extends StatelessWidget {
  const _BlessingsTabView({
    required this.player,
    required this.maxNormal,
    required this.isLocalSelf,
  });

  final PlayerState player;
  final int maxNormal;
  final bool isLocalSelf;

  @override
  Widget build(BuildContext context) {
    final normals = <OwnedBlessing>[];
    final extras = <OwnedBlessing>[];
    final ownedById = <BlessingId, OwnedBlessing>{};

    for (final b in player.blessings) {
      ownedById[b.id] = b;
      if (BlessingCatalog.byId(b.id).isSlotlessExtra) {
        extras.add(b);
      } else {
        normals.add(b);
      }
    }
    final ownedIds = ownedById.keys.toSet();
    final ownedLabel = isLocalSelf ? '已拥有' : '该玩家已拥有';

    return ListView(
      children: [
        for (int i = 0; i < maxNormal; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          if (i < normals.length)
            _blessingSlotCard(
              context,
              normals[i],
              ownedById: ownedById,
              ownedIds: ownedIds,
              ownedLabel: ownedLabel,
              index: i + 1,
            )
          else
            _emptyBlessingSlot(i + 1),
        ],
        if (extras.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            '附加祝福（不占用常规槽位）',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: EndfieldColors.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
          for (final ex in extras) ...[
            _blessingSlotCard(
              context,
              ex,
              ownedById: ownedById,
              ownedIds: ownedIds,
              ownedLabel: ownedLabel,
              isExtra: true,
            ),
            const SizedBox(height: 6),
          ],
        ],
      ],
    );
  }

  Widget _blessingSlotCard(
    BuildContext context,
    OwnedBlessing owned, {
    required Map<BlessingId, OwnedBlessing> ownedById,
    required Set<BlessingId> ownedIds,
    required String ownedLabel,
    int? index,
    bool isExtra = false,
  }) {
    final def = BlessingCatalog.byId(owned.id);
    final accent = isExtra
        ? EndfieldColors.yellow
        : EndfieldColors.archetypeColor(def.archetype);

    return GestureDetector(
      key: ValueKey('player_info_blessing_${def.id.name}'),
      onTap: () => showBlessingDetailDialog(
        context,
        def,
        owned: owned,
        ownedById: ownedById,
        ownedBlessingIds: ownedIds,
        ownedLabel: ownedLabel,
      ),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isExtra ? EndfieldColors.dialDark : Colors.white,
          border: Border(
            left: BorderSide(color: accent, width: 4),
            top: BorderSide(
              color: isExtra ? EndfieldColors.ink : EndfieldColors.borderBright,
            ),
            right: BorderSide(
              color: isExtra ? EndfieldColors.ink : EndfieldColors.borderBright,
            ),
            bottom: BorderSide(
              color: isExtra ? EndfieldColors.ink : EndfieldColors.borderBright,
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BlessingIconWidget(
              id: def.id,
              size: 38,
              accentColor: accent,
              isExtra: isExtra,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (index != null)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          color: EndfieldColors.bgSubtle,
                          child: Text(
                            '0$index',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.textSecondary,
                            ),
                          ),
                        ),
                      Flexible(
                        child: Text(
                          def.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: isExtra ? Colors.white : EndfieldColors.ink,
                          ),
                        ),
                      ),
                      if (owned.chosenSuit != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          color: EndfieldColors.yellow,
                          child: Text(
                            '${owned.chosenSuit!.label}${owned.chosenSuit!.symbol}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        color: isExtra
                            ? EndfieldColors.yellow
                            : EndfieldColors.bgSubtle,
                        child: Text(
                          isExtra ? '附加 · 不占槽位' : def.archetype.label,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: isExtra
                                ? EndfieldColors.ink
                                : EndfieldColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    def.description,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isExtra
                          ? EndfieldColors.dialMuted
                          : EndfieldColors.textBody,
                      height: 1.35,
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

  Widget _emptyBlessingSlot(int slotNumber) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: EndfieldColors.bgCanvas,
        border: Border.all(color: EndfieldColors.border),
      ),
      child: Row(
        children: [
          Text(
            '0$slotNumber',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: EndfieldColors.textMuted,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            '空槽位 — 可在巫术商店中购买常规祝福',
            style: TextStyle(
              fontSize: 11,
              color: EndfieldColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// TAB 2: 手牌 (Current Round Hand + Enchantment details)
// ============================================================================
class _HandTabView extends StatelessWidget {
  const _HandTabView({required this.player, this.hideFaces = false});
  final PlayerState player;
  final bool hideFaces;

  @override
  Widget build(BuildContext context) {
    if (player.hand.isEmpty) {
      return const Center(
        child: Text(
          '本轮暂未抽入手牌',
          style: TextStyle(color: EndfieldColors.textMuted, fontSize: 12.5),
        ),
      );
    }

    final enchantedCards = hideFaces
        ? const <PlayingCard>[]
        : player.hand.where((c) => c.enchantment != null).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final c in player.hand)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PlayingCardWidget(
                    card: c,
                    faceUp: !hideFaces && !c.isBlindHidden,
                    backEnchantment: hideFaces
                        ? (c.enchantment == CardEnchantment.ember
                              ? null
                              : c.enchantment)
                        : null,
                    width: 66,
                    height: 92,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (hideFaces)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white,
              border: const Border(
                left: BorderSide(color: EndfieldColors.cyanInk, width: 3),
              ),
            ),
            child: const Text(
              '盲盒牌桌生效中：对手手牌与点数在结算前保持暗置，进入结算阶段后逐席翻开。',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: EndfieldColors.textBody,
              ),
            ),
          )
        else if (enchantedCards.isNotEmpty) ...[
          const Text(
            '当前手牌附术说明',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: EndfieldColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.separated(
              itemCount: enchantedCards.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (_, idx) {
                final c = enchantedCards[idx];
                final ench = c.enchantment!;
                final enchTitle = c.isEmber
                    ? '${ench.label} ${c.resolvedEmberTier}阶'
                    : ench.label;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  color: Colors.white,
                  child: Text(
                    '${c.suit.symbol}${c.displayLabel} · 附术【$enchTitle】：${ench.description}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: EndfieldColors.textBody,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

// ============================================================================
// TAB 3: 牌库 (Unified Suit-Grouped Deck with Drawn/Discarded Status Overlays)
// ============================================================================
class _DeckTabView extends StatelessWidget {
  const _DeckTabView({
    required this.player,
    required this.isShopOrSettlement,
    this.hideRoundTracking = false,
  });

  final PlayerState player;
  final bool isShopOrSettlement;
  final bool hideRoundTracking;

  static const List<CardSuit> _suitOrder = [
    CardSuit.spade,
    CardSuit.diamond,
    CardSuit.club,
    CardSuit.heart,
  ];

  @override
  Widget build(BuildContext context) {
    final allCards = (isShopOrSettlement || hideRoundTracking)
        ? player.permanentDeck
        : _collectRoundDeckCards(player);
    final handIds = hideRoundTracking
        ? const <String>{}
        : player.hand.map((c) => c.id).toSet();
    final discardedIds = hideRoundTracking
        ? const <String>{}
        : player.discardedThisRound.map((c) => c.id).toSet();

    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            itemCount: _suitOrder.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, idx) {
              final suit = _suitOrder[idx];
              final suitCards = allCards.where((c) => c.suit == suit).toList()
                ..sort((a, b) => a.rank.index.compareTo(b.rank.index));

              return Container(
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: EndfieldColors.border),
                ),
                child: Row(
                  children: [
                    // Left Suit Badge + Count (mirrors Fig 2 left suit headers!)
                    Container(
                      width: 54,
                      color: EndfieldColors.bgSubtle,
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            suit.symbol,
                            style: TextStyle(
                              fontSize: 20,
                              height: 1.0,
                              color: suit.isRed
                                  ? EndfieldColors.magenta
                                  : EndfieldColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${suitCards.length} 张',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Suit Cards Row
                    Expanded(
                      child: suitCards.isEmpty
                          ? const Text(
                              '— 无该花色卡牌 —',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: EndfieldColors.textMuted,
                              ),
                            )
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: suitCards.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 5),
                              itemBuilder: (_, cIdx) {
                                final c = suitCards[cIdx];
                                final isDrawn =
                                    !isShopOrSettlement &&
                                    !hideRoundTracking &&
                                    handIds.contains(c.id);
                                final isDiscarded =
                                    !isShopOrSettlement &&
                                    !hideRoundTracking &&
                                    discardedIds.contains(c.id);

                                return _DeckCardTile(
                                  card: c,
                                  isDrawn: isDrawn,
                                  isDiscarded: isDiscarded,
                                );
                              },
                            ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              );
            },
          ),
        ),

        // Bottom-right Legend (hidden under Blind Box opponent inspection)
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: hideRoundTracking
              ? const [
                  Icon(
                    Icons.visibility_off_outlined,
                    size: 12,
                    color: EndfieldColors.cyanInk,
                  ),
                  SizedBox(width: 4),
                  Text(
                    '盲盒牌桌：已隐藏本轮已抽/已弃状态（牌库与火种阶数保持公开）',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: EndfieldColors.cyanInk,
                    ),
                  ),
                ]
              : [
                  _legendItem(Icons.back_hand, '本轮已抽出'),
                  const SizedBox(width: 14),
                  _legendItem(Icons.delete_outline, '本轮已弃置'),
                ],
        ),
      ],
    );
  }

  Widget _legendItem(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: EndfieldColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: EndfieldColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _DeckCardTile extends StatelessWidget {
  const _DeckCardTile({
    required this.card,
    required this.isDrawn,
    required this.isDiscarded,
  });

  final PlayingCard card;
  final bool isDrawn;
  final bool isDiscarded;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        PlayingCardWidget(card: card, width: 38, height: 50),
        if (isDrawn || isDiscarded)
          Positioned.fill(
            child: Container(
              color: isDiscarded
                  ? const Color(0x9E171819)
                  : const Color(0x73171819),
              alignment: Alignment.center,
              child: Icon(
                isDiscarded ? Icons.delete_outline : Icons.back_hand,
                size: 16,
                color: Colors.white,
                shadows: const [
                  Shadow(color: Color(0x99000000), blurRadius: 4),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
