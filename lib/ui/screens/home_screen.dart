import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../config/app_info.dart';
import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/catalog/round_modifier_catalog.dart';
import '../../engine/config/game_balance_config.dart';
import '../../engine/models/card_model.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import '../widgets/playing_card_widget.dart';
import 'codex_screen.dart';
import 'match_screen.dart';
import 'multiplayer_entry_screen.dart';
import 'rules_settings_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, this.heroRandomSeed});

  /// Optional deterministic RNG seed for the hero card-back easter egg
  /// (used by widget/screenshot tests; defaults to unseeded randomness).
  final int? heroRandomSeed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsNotifier = ref.read(appSettingsProvider.notifier);

    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact =
                    constraints.maxWidth < 740 || constraints.maxHeight < 350;

                return Row(
                  children: [
                    // Left Editorial Command Column
                    Expanded(
                      flex: 52,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Wrap(
                              spacing: 7,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const YhDiagonalStripes(width: 24, height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  color: EndfieldColors.ink,
                                  child: const Text(
                                    'PROTOCOL 21 // 01',
                                    style: TextStyle(
                                      color: EndfieldColors.yellow,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ),
                                const Text(
                                  '4人肉鸽构筑 21 点 · 单机观测台',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: EndfieldColors.textSecondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompact ? 6 : 10),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '巫数乱斗：改',
                                    style: TextStyle(
                                      fontSize: isCompact ? 38 : 48,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                      letterSpacing: 2.0,
                                      height: 1.02,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      color: EndfieldColors.yellow,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              color: EndfieldColors.bgSubtle,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'CARROTJACK ${AppInfo.versionTag} · ${BlessingCatalog.officialBlessings.length}+${BlessingCatalog.expandedBlessings.length} 祝福 · 11 卡包变化 · ${CardEnchantment.basicValues.length}+${CardEnchantment.values.length - CardEnchantment.basicValues.length} 附术 · ${RoundModifierCatalog.all.length} 异变',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: EndfieldColors.textBody,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: isCompact ? 12 : 18),

                            // Match Format & Card Pool Dual-Zone Selector Row
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 50,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '赛制模式 // FORMAT',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: EndfieldColors.textMuted,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          for (
                                            int i = 0;
                                            i < MatchFormat.values.length;
                                            i++
                                          ) ...[
                                            if (i > 0) const SizedBox(width: 4),
                                            Expanded(
                                              child: _HomeOptionChip(
                                                key: Key(
                                                  'home_match_format_${MatchFormat.values[i].name}',
                                                ),
                                                label: MatchFormat
                                                    .values[i]
                                                    .shortLabel,
                                                active:
                                                    settings.matchFormat ==
                                                    MatchFormat.values[i],
                                                onTap: () {
                                                  SoundService.instance.play(
                                                    GameSfx.uiClick,
                                                    enabled:
                                                        settings.sfxEnabled,
                                                  );
                                                  settingsNotifier
                                                      .setMatchFormat(
                                                        MatchFormat.values[i],
                                                      );
                                                },
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 50,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '卡池模式 // POOL',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: EndfieldColors.textMuted,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          for (
                                            int i = 0;
                                            i < CardPoolMode.values.length;
                                            i++
                                          ) ...[
                                            if (i > 0) const SizedBox(width: 4),
                                            Expanded(
                                              child: _HomeOptionChip(
                                                key: Key(
                                                  'home_card_pool_${CardPoolMode.values[i].name}',
                                                ),
                                                label: CardPoolMode
                                                    .values[i]
                                                    .label,
                                                active:
                                                    settings.cardPoolMode ==
                                                    CardPoolMode.values[i],
                                                highlightReverie:
                                                    CardPoolMode.values[i] ==
                                                    CardPoolMode.reverie,
                                                onTap: () {
                                                  SoundService.instance.play(
                                                    GameSfx.uiClick,
                                                    enabled:
                                                        settings.sfxEnabled,
                                                  );
                                                  settingsNotifier
                                                      .setCardPoolMode(
                                                        CardPoolMode.values[i],
                                                      );
                                                },
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompact ? 12 : 18),

                            // Primary CTA Row: Single-Player + Multiplayer Entry
                            Row(
                              children: [
                                Expanded(
                                  flex: 58,
                                  child: EndfieldButton(
                                    label: '开始 4 人对局',
                                    sublabel:
                                        '${settings.cardPoolMode.label} · ${settings.matchFormat.shortLabel}${settings.enableRoundModifiers ? ' · 异变' : ''} · AI${settings.aiDifficulty.label}',
                                    icon: Icons.play_arrow_rounded,
                                    onPressed: () {
                                      ref
                                          .read(
                                            matchControllerProvider.notifier,
                                          )
                                          .startNewMatch(
                                            difficulty: settings.aiDifficulty,
                                          );
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const MatchScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 42,
                                  child: EndfieldButton(
                                    label: '联机对战',
                                    sublabel: '局域网 / 好友开房',
                                    icon: Icons.groups_rounded,
                                    backgroundColor: EndfieldColors.dialDark,
                                    foregroundColor: Colors.white,
                                    onPressed: () {
                                      SoundService.instance.play(
                                        GameSfx.uiClick,
                                        enabled: settings.sfxEnabled,
                                      );
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const MultiplayerEntryScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompact ? 9 : 12),

                            // Compact Side-by-Side Secondary Nav Tiles
                            Row(
                              children: [
                                Expanded(
                                  child: _CompactNavTile(
                                    code: '01 // CODEX',
                                    title: '图鉴百科',
                                    subtitle: '祝福 · 卡包 · 附术 · 异变',
                                    accent: EndfieldColors.cyan,
                                    icon: Icons.menu_book,
                                    onTap: () {
                                      SoundService.instance.play(
                                        GameSfx.uiClick,
                                        enabled: settings.sfxEnabled,
                                      );
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const CodexScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _CompactNavTile(
                                    code: '02 // RULES',
                                    title: '规则与设置',
                                    subtitle: '赛制 · AI 难度 · 音效',
                                    accent: EndfieldColors.yellow,
                                    icon: Icons.tune,
                                    onTap: () {
                                      SoundService.instance.play(
                                        GameSfx.uiClick,
                                        enabled: settings.sfxEnabled,
                                      );
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const RulesSettingsScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),

                    // Right Live Hero Card Showcase Stage
                    Expanded(
                      flex: 48,
                      child: _HeroCardStage(
                        sfxEnabled: settings.sfxEnabled,
                        randomSeed: heroRandomSeed,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Rotary carousel showcase: tap a side card or swipe left/right and the whole fan
/// rotates so the chosen card always lands upright in the center. The card-back
/// slot is an easter egg — tap it while centered to flip out a random card.
class _HeroCardStage extends StatefulWidget {
  const _HeroCardStage({required this.sfxEnabled, this.randomSeed});
  final bool sfxEnabled;
  final int? randomSeed;

  @override
  State<_HeroCardStage> createState() => _HeroCardStageState();
}

class _HeroSlot {
  const _HeroSlot({required this.id, this.card});
  final String id;

  /// Null means the Endfield card-back easter-egg slot.
  final PlayingCard? card;
  bool get isBack => card == null;
}

class _HeroCardStageState extends State<_HeroCardStage> {
  static const List<_HeroSlot> _slots = [
    _HeroSlot(id: 'back'),
    _HeroSlot(
      id: 'j_retro',
      card: PlayingCard(
        id: 'hero_j_r',
        suit: CardSuit.spade,
        rank: CardRank.jack,
        enchantment: CardEnchantment.retrospect,
      ),
    ),
    _HeroSlot(
      id: 'k_gold',
      card: PlayingCard(
        id: 'hero_k_g',
        suit: CardSuit.heart,
        rank: CardRank.king,
        enchantment: CardEnchantment.gold,
      ),
    ),
    _HeroSlot(
      id: 'q_multi',
      card: PlayingCard(
        id: 'hero_q_m',
        suit: CardSuit.heart,
        rank: CardRank.queen,
        enchantment: CardEnchantment.multicolor,
      ),
    ),
    _HeroSlot(
      id: 'k_kingdom',
      card: PlayingCard(
        id: 'hero_k_k',
        suit: CardSuit.club,
        rank: CardRank.king,
        enchantment: CardEnchantment.kingdom,
      ),
    ),
  ];

  // Offset distance -> (x spread in card widths, y drop in card heights, scale, opacity)
  static const List<double> _spreadX = [0.0, 0.76, 1.32];
  static const List<double> _dropY = [-0.04, 0.07, 0.19];
  static const List<double> _scales = [1.06, 0.89, 0.79];
  static const List<double> _opacities = [1.0, 1.0, 0.86];
  static const double _degPerStep = 11.0;

  late final math.Random _rng = widget.randomSeed != null
      ? math.Random(widget.randomSeed)
      : math.Random();
  int _selected = 2; // Golden King Rabbit sits center by default
  bool _centerFlipped =
      false; // Flips card-back easter egg OR enchanted back preview
  PlayingCard? _revealedCard;
  int _revealSerial = 0;
  double _dragDx = 0;

  int _offsetOf(int i) {
    final n = _slots.length;
    var r = (i - _selected) % n;
    if (r > n ~/ 2) r -= n;
    return r;
  }

  void _play(GameSfx sfx, double volume) {
    SoundService.instance.play(
      sfx,
      enabled: widget.sfxEnabled,
      volumeScale: volume,
    );
  }

  void _select(int i) {
    if (i == _selected) return;
    _play(GameSfx.cardDeal, 0.55);
    setState(() {
      _selected = i;
      // Auto-reset flipped state when rotating away so the gallery stays tidy.
      _centerFlipped = false;
    });
  }

  void _step(int delta) {
    final n = _slots.length;
    _select((_selected + delta) % n);
  }

  void _onTapSlot(int i) {
    if (i != _selected) {
      _select(i);
      return;
    }
    _toggleCenterFlip();
  }

  void _toggleCenterFlip() {
    _play(GameSfx.cardFlip, 0.9);
    setState(() {
      if (_slots[_selected].isBack) {
        if (_centerFlipped) {
          _centerFlipped = false;
        } else {
          _revealSerial++;
          _revealedCard = _randomCard();
          _centerFlipped = true;
        }
      } else {
        _centerFlipped = !_centerFlipped;
      }
    });
  }

  PlayingCard _randomCard() {
    final enchanted = _rng.nextDouble() < 0.7;
    final ench = enchanted
        ? CardEnchantment.values[_rng.nextInt(CardEnchantment.values.length)]
        : null;
    return PlayingCard(
      id: 'hero_egg_$_revealSerial',
      suit: CardSuit.values[_rng.nextInt(CardSuit.values.length)],
      rank: CardRank.values[_rng.nextInt(CardRank.values.length)],
      enchantment: ench,
      emberTier: ench == CardEnchantment.ember ? 1 + _rng.nextInt(3) : null,
    );
  }

  static String _emberTierSummary(int tier) {
    return switch (tier.clamp(1, 3)) {
      1 => '抽到消耗：本轮上限 -1；未爆 +2 金并升至 2 阶传出；爆牌销毁。',
      2 => '抽到消耗：本轮上限 -2；未爆 +3 金/+3 额外并升 3 阶传出；爆牌对手各 +1 金。',
      _ => '抽到消耗：本轮上限 -3；未爆拆弹 +4 金/+8 额外并销毁；爆牌对手各 +2 金。',
    };
  }

  ({String tag, String title, String body, String hint, bool isReverieTag})
  _infoFor(int i) {
    final slot = _slots[i];
    final isFlipped = i == _selected && _centerFlipped;

    if (slot.isBack) {
      if (!isFlipped || _revealedCard == null) {
        return (
          tag: '彩蛋',
          title: 'ENDFIELD 卡背',
          body: '点击翻开，随机抽出一张牌。',
          hint: '点击翻牌',
          isReverieTag: false,
        );
      }
      final c = _revealedCard!;
      final rankTag = switch (c.rank) {
        CardRank.ace => ' · 王牌',
        CardRank.jack => ' · 侍从兔',
        CardRank.queen => ' · 王后兔',
        CardRank.king => ' · 国王兔',
        _ => '',
      };
      final title = '${c.suit.label}${c.rank.label}$rankTag';
      final ench = c.enchantment;
      if (ench == null) {
        return (
          tag: '普通牌',
          title: title,
          body: '没有附术的普通牌。',
          hint: '点击盖回',
          isReverieTag: false,
        );
      }
      if (ench == CardEnchantment.ember) {
        final tier = c.resolvedEmberTier;
        return (
          tag: '附术·火种 $tier阶',
          title: title,
          body: _emberTierSummary(tier),
          hint: '点击盖回',
          isReverieTag: true,
        );
      }
      return (
        tag: '附术·${ench.label}',
        title: title,
        body: ench.description,
        hint: '点击盖回',
        isReverieTag: false,
      );
    }

    final c = slot.card!;
    final ench = c.enchantment!;
    if (isFlipped) {
      return (
        tag: '附术卡背',
        title: '附术·${ench.label} 卡背',
        body: '牌堆顶为${ench.label}牌时显示此卡背。',
        hint: '点击翻回',
        isReverieTag: false,
      );
    }
    final rankTag = switch (c.rank) {
      CardRank.ace => ' · 王牌',
      CardRank.jack => ' · 侍从兔',
      CardRank.queen => ' · 王后兔',
      CardRank.king => ' · 国王兔',
      _ => '',
    };
    return (
      tag: '附术·${ench.label}',
      title: '${c.suit.label}${c.rank.label}$rankTag',
      body: ench.description,
      hint: '点击看卡背',
      isReverieTag: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        const infoH = 56.0;
        const dotsH = 14.0;
        final stageH = math.max(120.0, h - infoH - dotsH - 4);
        // Balanced 1.44 ratio matching enchanted backs (380x550 = 1.447) closely
        // and keeping normal_back (682x1024 = 1.501) distortion well within ~4%.
        final cardW = math.min(w * 0.265, stageH * 0.45).clamp(55.0, 98.0);
        final cardH = cardW * 1.44;
        final cx = w / 2;
        final cy = stageH * 0.52;

        // Far cards paint first, the centered card paints last (on top).
        final order = List<int>.generate(_slots.length, (i) => i)
          ..sort((a, b) => _offsetOf(b).abs().compareTo(_offsetOf(a).abs()));

        final info = _infoFor(_selected);

        return GestureDetector(
          key: const Key('hero_stage'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _dragDx = 0,
          onHorizontalDragUpdate: (d) => _dragDx += d.delta.dx,
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (_dragDx.abs() > 24 || v.abs() > 320) {
              _step((_dragDx != 0 ? _dragDx : v) < 0 ? 1 : -1);
            }
            _dragDx = 0;
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Precision blueprint compass backdrop
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: stageH,
                child: CustomPaint(painter: _HeroBackdropPainter()),
              ),

              Positioned(
                left: 10,
                top: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      color: EndfieldColors.yellow,
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'SPECIMEN // 滑动或点击切换',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.textMuted,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),

              // Static yellow focus rail under the centered slot
              Positioned(
                left: cx - cardW * 0.42,
                top: cy + cardH * _scales[0] / 2 + 7,
                width: cardW * 0.84,
                height: 3,
                child: Container(color: EndfieldColors.yellow),
              ),

              // Rotary card fan: AnimatedPositioned is a direct Stack child with a
              // stable ValueKey so Z-order changes never mispair card animations.
              for (final i in order)
                AnimatedPositioned(
                  key: ValueKey('hero_pos_${_slots[i].id}'),
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  left:
                      cx -
                      cardW / 2 +
                      _offsetOf(i).sign.toDouble() *
                          _spreadX[_offsetOf(i).abs().clamp(0, 2)] *
                          cardW,
                  top:
                      cy -
                      cardH / 2 +
                      _dropY[_offsetOf(i).abs().clamp(0, 2)] * cardH,
                  width: cardW,
                  height: cardH,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 320),
                    opacity: _opacities[_offsetOf(i).abs().clamp(0, 2)],
                    child: AnimatedRotation(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      turns: (_offsetOf(i) * _degPerStep) / 360.0,
                      child: AnimatedScale(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        scale: _scales[_offsetOf(i).abs().clamp(0, 2)],
                        child: GestureDetector(
                          key: Key('hero_tap_${_slots[i].id}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onTapSlot(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 320),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(3.0),
                              boxShadow: [
                                BoxShadow(
                                  color: _offsetOf(i) == 0
                                      ? const Color(0x40152331)
                                      : const Color(0x1C152331),
                                  blurRadius: _offsetOf(i) == 0 ? 20 : 8,
                                  offset: Offset(0, _offsetOf(i) == 0 ? 10 : 4),
                                ),
                              ],
                            ),
                            child: _slots[i].isBack
                                ? _FlipRevealCard(
                                    showFace: i == _selected && _centerFlipped,
                                    card: _revealedCard,
                                    width: cardW,
                                    height: cardH,
                                  )
                                : _FlipRevealCard(
                                    showFace:
                                        !(i == _selected && _centerFlipped),
                                    card: _slots[i].card,
                                    backEnchantment:
                                        _slots[i].card?.enchantment,
                                    width: cardW,
                                    height: cardH,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Position dots
              Positioned(
                left: 0,
                right: 0,
                bottom: infoH + 4,
                height: dotsH,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i < _slots.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        width: i == _selected ? 14 : 5,
                        height: 5,
                        color: i == _selected
                            ? EndfieldColors.ink
                            : const Color(0xFFC3CAD0),
                      ),
                  ],
                ),
              ),

              // Info strip: tag + title + effect, with prev/next arrows
              Positioned(
                left: 4,
                right: 4,
                bottom: 0,
                height: infoH,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: EndfieldColors.borderBright),
                  ),
                  child: Row(
                    children: [
                      _HeroArrowButton(
                        key: const Key('hero_prev'),
                        icon: Icons.chevron_left,
                        onTap: () => _step(-1),
                      ),
                      Container(width: 3, color: EndfieldColors.yellow),
                      const SizedBox(width: 6),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Column(
                            key: ValueKey(
                              '${info.tag}|${info.title}|${info.body}',
                            ),
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    color: info.isReverieTag
                                        ? EndfieldColors.cyanInk
                                        : EndfieldColors.ink,
                                    child: Text(
                                      info.tag,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: info.isReverieTag
                                            ? Colors.white
                                            : EndfieldColors.yellow,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      info.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    info.hint,
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: EndfieldColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2.5),
                              Text(
                                info.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  height: 1.22,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _HeroArrowButton(
                        key: const Key('hero_next'),
                        icon: Icons.chevron_right,
                        onTap: () => _step(1),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroArrowButton extends StatelessWidget {
  const _HeroArrowButton({super.key, required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 28,
        height: double.infinity,
        child: Icon(icon, size: 19, color: EndfieldColors.ink),
      ),
    );
  }
}

/// 3D Y-axis flip card used on HomeScreen both for:
/// - the card-back easter egg (back -> random face), and
/// - the 4 enchanted showcase cards (face -> official enchanted card back).
class _FlipRevealCard extends StatelessWidget {
  const _FlipRevealCard({
    required this.showFace,
    required this.card,
    required this.width,
    required this.height,
    this.backEnchantment,
  });

  final bool showFace;
  final PlayingCard? card;
  final CardEnchantment? backEnchantment;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: showFace ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 440),
      curve: Curves.easeInOutCubic,
      builder: (context, v, _) {
        final renderFace = v >= 0.5 && card != null;
        final angle = renderFace ? (v - 1.0) * math.pi : v * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle),
          child: PlayingCardWidget(
            card: renderFace ? card : null,
            faceUp: renderFace,
            backEnchantment: backEnchantment,
            width: width,
            height: height,
          ),
        );
      },
    );
  }
}

class _HeroBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.51);
    final maxR = math.min(size.width, size.height) * 0.44;

    // Subtle dark-tinted drafting disc behind the card fan
    canvas.drawCircle(
      center,
      maxR * 0.78,
      Paint()..color = const Color(0xFFECEFE9),
    );
    canvas.drawCircle(
      center,
      maxR * 0.78,
      Paint()
        ..color = const Color(0xFFCFD6DC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Outer precision compass ring
    canvas.drawCircle(
      center,
      maxR * 0.96,
      Paint()
        ..color = const Color(0xFF152331).withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );

    // 24 radial instrument ticks on the outer compass ring
    final tickPaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.14)
      ..strokeWidth = 1.0;
    for (int i = 0; i < 24; i++) {
      final a = (i / 24) * 2 * math.pi;
      final isMajor = i % 6 == 0;
      final r1 = maxR * (isMajor ? 0.89 : 0.93);
      final r2 = maxR * 0.98;
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * r1,
        center + Offset(math.cos(a), math.sin(a)) * r2,
        isMajor
            ? (Paint()
                ..color = EndfieldColors.yellow
                ..strokeWidth = 1.8)
            : tickPaint,
      );
    }

    // Crisp corner L-brackets framing the hero showcase stage
    final bracketPaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const len = 12.0;
    const pad = 2.0;
    final tl = Offset(pad, pad);
    final tr = Offset(size.width - pad, pad);
    final bl = Offset(pad, size.height - pad);
    final br = Offset(size.width - pad, size.height - pad);
    canvas.drawLine(tl, tl + const Offset(len, 0), bracketPaint);
    canvas.drawLine(tl, tl + const Offset(0, len), bracketPaint);
    canvas.drawLine(tr, tr + const Offset(-len, 0), bracketPaint);
    canvas.drawLine(tr, tr + const Offset(0, len), bracketPaint);
    canvas.drawLine(bl, bl + const Offset(len, 0), bracketPaint);
    canvas.drawLine(bl, bl + const Offset(0, -len), bracketPaint);
    canvas.drawLine(br, br + const Offset(-len, 0), bracketPaint);
    canvas.drawLine(br, br + const Offset(0, -len), bracketPaint);

    // Subtle yellow horizontal accent arc near the bottom rim
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: maxR * 0.84),
      math.pi * 0.32,
      math.pi * 0.36,
      false,
      Paint()
        ..color = EndfieldColors.yellow.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CompactNavTile extends StatelessWidget {
  const _CompactNavTile({
    required this.code,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.icon,
    required this.onTap,
  });

  final String code;
  final String title;
  final String subtitle;
  final Color accent;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ChamferPanel(
        cut: 0,
        elevated: true,
        color: Colors.white,
        borderColor: EndfieldColors.borderBright,
        accentStripeColor: accent,
        padding: const EdgeInsets.fromLTRB(10, 9, 9, 9),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              color: EndfieldColors.dialDark,
              alignment: Alignment.center,
              child: Icon(icon, color: accent, size: 15),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.textMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: EndfieldColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward,
              size: 14,
              color: EndfieldColors.ink,
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeOptionChip extends StatelessWidget {
  const _HomeOptionChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.highlightReverie = false,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool highlightReverie;

  @override
  Widget build(BuildContext context) {
    final isReverieActive = active && highlightReverie;
    final bgColor = isReverieActive
        ? EndfieldColors.cyanInk
        : (active ? EndfieldColors.ink : Colors.white);
    final borderColor = isReverieActive
        ? EndfieldColors.ink
        : (active ? EndfieldColors.ink : EndfieldColors.borderBright);
    final dotColor = isReverieActive
        ? EndfieldColors.cyan
        : EndfieldColors.yellow;
    final textColor = isReverieActive
        ? Colors.white
        : (active ? EndfieldColors.yellow : EndfieldColors.ink);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5.5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(
            color: borderColor,
            width: isReverieActive ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (active) ...[
              Container(width: 5, height: 5, color: dotColor),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
