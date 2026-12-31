import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/game_state.dart';
import '../models/player_model.dart';
import '../models/shop_model.dart';
import '../models/trigger_event.dart';

/// Projects an authoritative [GameState] into a viewer-safe snapshot for [viewerId].
///
/// Security invariants:
/// 1. Every seat's [PlayerState.drawPile] (including [viewerId]'s own) is sorted
///    deterministically by `(suit, rank, id)` so clients can inspect remaining deck
///    composition without ever learning real draw order.
/// 2. Non-viewer seats never receive hidden [StepDecision] values (`draw`/`stand`
///    are mapped to [StepDecision.lockedHidden] during [GamePhase.stepDecision]).
/// 3. Non-viewer seats never receive shop slot contents, locked slots,
///    [ShopState.lastPackLoot], [PlayerState.freeAllPacksUsedThisShop], or
///    [PendingInteraction] candidates (e.g. 入伍检查 top-3, 回溯, pack choices).
/// 4. Public round & standings state — including
///    [PlayerState.sevenTransgressionCount] (outside 《盲盒牌桌》),
///    [PlayerState.colossusOverstepTriggeredThisRound],
///    [PlayerState.carrotPoints],
///    [PlayerState.roundWinCount], [PlayerState.bustCount],
///    [PlayerState.bestRoundPoints], and [PlayerState.roundBonusCarrotPoints] —
///    is preserved verbatim for all viewers so opponent clients evaluate visible
///    hands (e.g. 4–5 sevens locked at 21, or colossus overstep forced stand)
///    and points leaderboards consistently with the server.
/// 5. [PlayerState.shopSeenBlessingCounts] and [PlayerState.roundStartEmberIds]
///    are internal server state and are always cleared on projected snapshots
///    for every seat.
/// 6. [CardEnchantment.ember] on the top of any drawPile is always disguised as
///    `null` (`topDrawEnchantment`) so even the seat owner cannot peek at embers.
/// 7. Under 《盲盒牌桌》 ([GameState.isPlayerBlindHiddenFor]), unrevealed
///    opponent hands, round discards, drawPile contents, round point
///    adjustments, current-round battle logs, and unrevealed opponent
///    [TriggerEvent] payloads / seat snapshots are redacted seat-by-seat until
///    each seat is revealed during [GamePhase.settlingEffects].
abstract final class StateProjector {
  static int _compareCardsDeterministically(PlayingCard a, PlayingCard b) {
    final suitCmp = a.suit.index.compareTo(b.suit.index);
    if (suitCmp != 0) return suitCmp;
    final rankCmp = a.rank.index.compareTo(b.rank.index);
    if (rankCmp != 0) return rankCmp;
    final enchA = a.enchantment?.index ?? -1;
    final enchB = b.enchantment?.index ?? -1;
    if (enchA != enchB) return enchA.compareTo(enchB);
    final tierA = a.resolvedEmberTier;
    final tierB = b.resolvedEmberTier;
    if (tierA != tierB) return tierA.compareTo(tierB);
    return a.id.compareTo(b.id);
  }

  static List<PlayingCard> _sanitizedDrawPile(List<PlayingCard> pile) {
    if (pile.length <= 1) return List<PlayingCard>.unmodifiable(pile);
    final sorted = [...pile]..sort(_compareCardsDeterministically);
    return List<PlayingCard>.unmodifiable(sorted);
  }

  static PlayingCard _blindMaskCard(
    PlayingCard card, {
    required bool keepBackEnchantment,
  }) {
    final backEnch =
        keepBackEnchantment && card.enchantment != CardEnchantment.ember
        ? card.enchantment
        : null;
    return PlayingCard(
      id: card.id,
      suit: CardSuit.spade,
      rank: CardRank.two,
      enchantment: backEnch,
      isTemporary: card.isTemporary,
      isBlindHidden: true,
    );
  }

  static List<PlayingCard> _blindHiddenDrawPile(PlayerState p) {
    if (p.drawPile.isEmpty) return const [];
    return List<PlayingCard>.unmodifiable([
      for (int i = 0; i < p.drawPile.length; i++)
        PlayingCard(
          id: 'blind_draw_${p.id}_$i',
          suit: CardSuit.spade,
          rank: CardRank.two,
          isBlindHidden: true,
        ),
    ]);
  }

  static GameState projectForViewer(GameState raw, String viewerId) {
    final hasBlindHidden = raw.hasAnyBlindHiddenOpponentFor(viewerId);
    final projectedPlayers = <PlayerState>[
      for (final p in raw.players)
        _projectPlayer(
          p,
          raw.phase,
          viewerId,
          blindHidden: raw.isPlayerBlindHiddenFor(p.id, viewerId),
        ),
    ];

    final projectedEvents = hasBlindHidden
        ? projectEventsForViewer(raw, raw.lastDispatchEvents, viewerId)
        : raw.lastDispatchEvents;

    final projectedActiveEvent =
        hasBlindHidden && raw.activePlaybackEvent != null
        ? projectEventsForViewer(raw, [
            raw.activePlaybackEvent!,
          ], viewerId).first
        : raw.activePlaybackEvent;

    final projectedSnapshots =
        hasBlindHidden && raw.playbackSeatSnapshots.isNotEmpty
        ? Map<String, VisualSeatSnapshot>.unmodifiable({
            for (final entry in raw.playbackSeatSnapshots.entries)
              entry.key: raw.isPlayerBlindHiddenFor(entry.key, viewerId)
                  ? VisualSeatSnapshot(
                      currentPoints: 0,
                      pointLimit: entry.value.pointLimit,
                      extraPoints: 0,
                      busted: entry.value.busted,
                    )
                  : entry.value,
          })
        : raw.playbackSeatSnapshots;

    final projectedBattleLog = hasBlindHidden
        ? _projectBattleLog(raw, viewerId)
        : raw.battleLog;

    return raw.copyWith(
      players: List<PlayerState>.unmodifiable(projectedPlayers),
      lastDispatchEvents: projectedEvents,
      activePlaybackEvent: projectedActiveEvent,
      playbackSeatSnapshots: projectedSnapshots,
      battleLog: projectedBattleLog,
    );
  }

  /// Redacts unrevealed opponent-private card faces, scores, and point
  /// snapshots in [events] using [GameState.isPlayerBlindHiddenFor].
  /// Returns [events] untouched when no opponent is blind-hidden for [viewerId].
  static List<TriggerEvent> projectEventsForViewer(
    GameState raw,
    List<TriggerEvent> events,
    String viewerId,
  ) {
    if (!raw.hasAnyBlindHiddenOpponentFor(viewerId) || events.isEmpty) {
      return events;
    }
    return List<TriggerEvent>.unmodifiable([
      for (final ev in events) _projectEventForBlindBox(raw, ev, viewerId),
    ]);
  }

  static TriggerEvent _projectEventForBlindBox(
    GameState raw,
    TriggerEvent ev,
    String viewerId,
  ) {
    final sanitizedDeltas = List<TriggerSeatDelta>.unmodifiable([
      for (final d in ev.seatDeltas)
        raw.isPlayerBlindHiddenFor(d.playerId, viewerId)
            ? TriggerSeatDelta(
                seatIndex: d.seatIndex,
                playerId: d.playerId,
                limitDelta: d.limitDelta,
                snapshot: d.snapshot == null
                    ? null
                    : VisualSeatSnapshot(
                        currentPoints: 0,
                        pointLimit: d.snapshot!.pointLimit,
                        extraPoints: 0,
                        busted: d.snapshot!.busted,
                      ),
              )
            : d,
    ]);

    if (!raw.isPlayerBlindHiddenFor(ev.playerId, viewerId)) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: ev.effects,
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: ev.isBlindCardReveal,
        subjectCardId: ev.subjectCardId,
        cardMutations: ev.cardMutations,
        removedCardIds: ev.removedCardIds,
        discardedCard: ev.discardedCard,
        discardedHandIndex: ev.discardedHandIndex,
        emberCoolingFromPlayerId: ev.emberCoolingFromPlayerId,
        emberCoolingToPlayerId: ev.emberCoolingToPlayerId,
        emberCoolingFromTier: ev.emberCoolingFromTier,
        emberCoolingToTier: ev.emberCoolingToTier,
        seatDeltas: sanitizedDeltas,
      );
    }

    // Opponent event under 《盲盒牌桌》
    if (ev.timing == TriggerTiming.cardDraw) {
      final maskedEnch = ev.enchantment == CardEnchantment.ember
          ? null
          : ev.enchantment;
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: '抽牌（暗牌）',
        sourceSubtitle: ev.enchantment == CardEnchantment.retrospect
            ? '附术·回溯待决'
            : '盲盒暗置',
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.card, label: '暗置入手 1 张牌'),
        ],
        blessingId: ev.blessingId,
        enchantment: maskedEnch,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        subjectCardId: ev.subjectCardId,
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.blessingId == BlessingId.guiYi && ev.cardMutations.isNotEmpty) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '将抽到的暗牌变为选定花色',
          ),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        subjectCardId: ev.subjectCardId,
        cardMutations: const [],
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.blessingId == BlessingId.ceFeng && ev.cardMutations.isNotEmpty) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '将抽到的暗牌转化为随机肖像牌',
          ),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        subjectCardId: ev.subjectCardId,
        cardMutations: const [],
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.blessingId == BlessingId.huanXue && ev.cardMutations.isNotEmpty) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreDown,
            label: '牌面点数 -1',
          ),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        subjectCardId: ev.subjectCardId,
        cardMutations: const [],
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.blessingId == BlessingId.caiJun && ev.discardedCard != null) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '丢弃第 1 张手牌（暗牌）',
          ),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        discardedCard: _blindMaskCard(
          ev.discardedCard!,
          keepBackEnchantment: true,
        ),
        discardedHandIndex: ev.discardedHandIndex,
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.enchantment == CardEnchantment.retrospect &&
        ev.discardedCard != null) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.card, label: '丢弃了抽到的暗牌'),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        discardedCard: _blindMaskCard(
          ev.discardedCard!,
          keepBackEnchantment: true,
        ),
        discardedHandIndex: ev.discardedHandIndex,
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.timing == TriggerTiming.bust) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.bust, label: '点数超出上限'),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.blessingId == BlessingId.mingJie) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '阻止爆牌，点数转为溢出值',
          ),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        seatDeltas: sanitizedDeltas,
      );
    }

    if (ev.blessingId == BlessingId.juXiangYueJie) {
      return TriggerEvent(
        id: ev.id,
        seatIndex: ev.seatIndex,
        playerId: ev.playerId,
        playerName: ev.playerName,
        timing: ev.timing,
        sourceName: ev.sourceName,
        sourceSubtitle: ev.sourceSubtitle,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '阻止爆牌，保留点数并强制停牌',
          ),
        ],
        blessingId: ev.blessingId,
        enchantment: ev.enchantment,
        modifierId: ev.modifierId,
        isBlindCardReveal: true,
        seatDeltas: sanitizedDeltas,
      );
    }

    final isCardBackConsume =
        ev.enchantment == CardEnchantment.ember ||
        (ev.subjectCardId != null &&
            (ev.enchantment == CardEnchantment.gold ||
                ev.enchantment == CardEnchantment.kingdom));

    final maskedDiscarded = ev.discardedCard == null
        ? null
        : _blindMaskCard(ev.discardedCard!, keepBackEnchantment: true);

    final maskedMutations = ev.cardMutations.isEmpty
        ? const <CardMutationRecord>[]
        : List<CardMutationRecord>.unmodifiable([
            for (final m in ev.cardMutations)
              CardMutationRecord(
                before: _blindMaskCard(m.before, keepBackEnchantment: true),
                after: _blindMaskCard(m.after, keepBackEnchantment: true),
              ),
          ]);

    return TriggerEvent(
      id: ev.id,
      seatIndex: ev.seatIndex,
      playerId: ev.playerId,
      playerName: ev.playerName,
      timing: ev.timing,
      sourceName: ev.sourceName,
      sourceSubtitle: ev.sourceSubtitle,
      effects: ev.effects,
      blessingId: ev.blessingId,
      enchantment: ev.enchantment,
      modifierId: ev.modifierId,
      isBlindCardReveal:
          ev.isBlindCardReveal ||
          isCardBackConsume ||
          maskedDiscarded != null ||
          maskedMutations.isNotEmpty,
      subjectCardId: ev.subjectCardId,
      cardMutations: maskedMutations,
      removedCardIds: ev.removedCardIds,
      discardedCard: maskedDiscarded,
      discardedHandIndex: ev.discardedHandIndex,
      emberCoolingFromPlayerId: ev.emberCoolingFromPlayerId,
      emberCoolingToPlayerId: ev.emberCoolingToPlayerId,
      emberCoolingFromTier: ev.emberCoolingFromTier,
      emberCoolingToTier: ev.emberCoolingToTier,
      seatDeltas: sanitizedDeltas,
    );
  }

  static List<String> _projectBattleLog(GameState raw, String viewerId) {
    if (raw.battleLog.isEmpty) return raw.battleLog;
    final roundPrefix = '[R${raw.roundNumber}·S';
    final roundHeaderPrefix1 = '=== 第 ${raw.roundNumber} 轮';
    final roundHeaderPrefix2 = '=== 第 ${raw.roundNumber}/';
    final oppNames = [
      for (final p in raw.players)
        if (raw.isPlayerBlindHiddenFor(p.id, viewerId)) p.name,
    ]..sort((a, b) => b.length.compareTo(a.length));
    if (oppNames.isEmpty) return raw.battleLog;

    int currentRoundStartIdx = -1;
    for (int i = raw.battleLog.length - 1; i >= 0; i--) {
      final line = raw.battleLog[i];
      if (line.startsWith(roundHeaderPrefix1) ||
          line.startsWith(roundHeaderPrefix2)) {
        currentRoundStartIdx = i;
        break;
      }
    }

    final out = <String>[];
    for (int i = 0; i < raw.battleLog.length; i++) {
      final line = raw.battleLog[i];
      final inCurrentRound =
          (currentRoundStartIdx >= 0 && i >= currentRoundStartIdx) ||
          line.startsWith(roundPrefix);
      if (!inCurrentRound) {
        out.add(line);
        continue;
      }

      if (line.startsWith(roundPrefix)) {
        final closeBracket = line.indexOf('] ');
        if (closeBracket >= 0) {
          final prefix = line.substring(0, closeBracket + 2);
          final body = line.substring(closeBracket + 2);
          final matchedOpp = _matchPrefixName(body, oppNames, delimiter: ' ');
          if (matchedOpp != null) {
            if (body.contains('选择停牌')) {
              out.add('$prefix$matchedOpp 选择停牌（盲盒隐藏）');
            } else if (body.contains('牌库已空，自动停牌')) {
              out.add(line);
            } else if (body.contains('回溯丢弃')) {
              out.add('$prefix$matchedOpp 回溯丢弃暗牌');
            } else if (body.contains('抽牌') ||
                body.contains('入伍检查选抽') ||
                body.contains('回溯保留')) {
              final bustedTag = line.contains('[爆牌]') ? ' [爆牌]' : '';
              out.add('$prefix$matchedOpp 暗置入手 1 张牌$bustedTag');
            } else {
              out.add('$prefix$matchedOpp 触发盲盒效果');
            }
            continue;
          }
        }
        out.add(line);
        continue;
      }

      if (line.startsWith('  ↳ ')) {
        final body = line.substring(4);
        final matchedOpp = _matchPrefixName(body, oppNames, delimiter: '：');
        if (matchedOpp != null) {
          final detail = body.substring(matchedOpp.length + 1);
          if (_isSafePublicClueLog(detail)) {
            out.add(line);
          } else if (detail.startsWith('爆牌！')) {
            out.add('  ↳ $matchedOpp：爆牌！');
          } else if (detail.startsWith('换血')) {
            out.add('  ↳ $matchedOpp：换血触发');
          } else if (detail.startsWith('“归一”') || detail.startsWith('归一')) {
            out.add('  ↳ $matchedOpp：“归一”触发（暗牌改色）');
          } else if (detail.startsWith('册封')) {
            out.add('  ↳ $matchedOpp：册封触发（暗牌转为肖像）');
          } else if (detail.startsWith('协同作战')) {
            out.add('  ↳ $matchedOpp：协同作战触发（本轮上限 +4）');
          } else if (detail.startsWith('聚沙成塔')) {
            out.add('  ↳ $matchedOpp：聚沙成塔触发（本轮上限 +1）');
          } else if (detail.startsWith('裁军')) {
            out.add('  ↳ $matchedOpp：裁军：丢弃第 1 张手牌（暗牌）');
          } else if (detail.startsWith('命结')) {
            out.add('  ↳ $matchedOpp：命结触发（阻止爆牌）');
          } else if (detail.startsWith('巨像越界')) {
            out.add('  ↳ $matchedOpp：巨像越界触发（强制停牌）');
          } else {
            out.add('  ↳ $matchedOpp：触发效果（盲盒隐藏）');
          }
          continue;
        }
      }

      out.add(line);
    }
    return List<String>.unmodifiable(out);
  }

  static String? _matchPrefixName(
    String text,
    List<String> namesDesc, {
    required String delimiter,
  }) {
    for (final name in namesDesc) {
      if (text.startsWith('$name$delimiter')) {
        return name;
      }
    }
    return null;
  }

  static bool _isSafePublicClueLog(String detail) {
    const safePrefixes = [
      '忌惮',
      '一即为三',
      '7的挽歌',
      '附术·黄金',
      '附术·王国',
      '附术·火种',
      '火种',
      '3 阶火种',
      '2 阶火种',
      '1 阶火种',
      '无合适目标，火种安全熄灭',
      '收到 ',
      '异变·',
      '不义之财',
      '虚张声势',
      '暴君',
      '复生',
      '达到手牌上限',
      '孤注一掷',
    ];
    for (final p in safePrefixes) {
      if (detail.startsWith(p)) return true;
    }
    return false;
  }

  static PlayerState _projectPlayer(
    PlayerState p,
    GamePhase phase,
    String viewerId, {
    required bool blindHidden,
  }) {
    final rawTopEnch = p.drawPile.isEmpty ? null : p.drawPile.first.enchantment;
    // Ember cards always disguise their card back as normal (never leak top-deck ember).
    final topEnch = rawTopEnch == CardEnchantment.ember ? null : rawTopEnch;
    final sanitizedPile = _sanitizedDrawPile(p.drawPile);
    if (p.id == viewerId) {
      return p.copyWith(
        drawPile: sanitizedPile,
        topDrawEnchantment: topEnch,
        clearTopDrawEnchantment: topEnch == null,
        drawPileProjected: true,
        roundStartEmberIds: const [],
        shopSeenBlessingCounts: const {},
      );
    }

    // Hide draw vs stand choice during simultaneous decision phase while
    // preserving whether the opponent has locked in a decision.
    final projectedDecision =
        phase == GamePhase.stepDecision && p.stepDecision != StepDecision.none
        ? StepDecision.lockedHidden
        : p.stepDecision;

    // Preserve only opponent shop readiness so the UI can show who is still shopping.
    final projectedShop = p.shopState == null
        ? null
        : ShopState(
            slots: const [],
            blessingDiscountActive: false,
            refreshesDone: 0,
            ready: p.shopState!.ready,
          );

    if (blindHidden) {
      return p.copyWith(
        hand: List<PlayingCard>.unmodifiable([
          for (final c in p.hand) _blindMaskCard(c, keepBackEnchantment: true),
        ]),
        discardedThisRound: List<PlayingCard>.unmodifiable([
          for (final c in p.discardedThisRound)
            _blindMaskCard(c, keepBackEnchantment: true),
        ]),
        drawPile: _blindHiddenDrawPile(p),
        topDrawEnchantment: topEnch,
        clearTopDrawEnchantment: topEnch == null,
        drawPileProjected: true,
        roundPointAdjustment: 0,
        sevenTransgressionCount: 0,
        roundStartEmberIds: const [],
        guiYiUsedThisRound: false,
        ceFengUsedThisRound: false,
        faceCardsDrawnThisRound: 0,
        xieTongTriggersThisRound: 0,
        stepDecision: projectedDecision,
        freeAllPacksUsedThisShop: 0,
        shopState: projectedShop,
        clearShopState: projectedShop == null,
        lockedShopSlots: const [],
        shopSeenBlessingCounts: const {},
        pendingInteractions: const [],
        roundLogs: const [],
      );
    }

    return p.copyWith(
      drawPile: sanitizedPile,
      topDrawEnchantment: topEnch,
      clearTopDrawEnchantment: topEnch == null,
      drawPileProjected: true,
      roundStartEmberIds: const [],
      stepDecision: projectedDecision,
      freeAllPacksUsedThisShop: 0,
      shopState: projectedShop,
      clearShopState: projectedShop == null,
      lockedShopSlots: const [],
      shopSeenBlessingCounts: const {},
      pendingInteractions: const [],
    );
  }
}
