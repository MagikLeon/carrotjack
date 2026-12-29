import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/catalog/pack_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../state/animation_timings.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import '../widgets/blessing_badge.dart';
import '../widgets/playing_card_widget.dart';
import '../widgets/ultimate_vfx_overlay.dart';
import '../widgets/wushu_icon.dart';

class CodexScreen extends ConsumerStatefulWidget {
  const CodexScreen({super.key});

  @override
  ConsumerState<CodexScreen> createState() => _CodexScreenState();
}

class _CodexScreenState extends ConsumerState<CodexScreen> {
  int _tab = 0; // 0: 祝福(55+5), 1: 卡包与变化(11), 2: 附术(4)
  BlessingSource? _selectedSource;
  BlessingArchetype? _selectedArchetype;
  String _query = '';
  TriggerEvent? _previewEvent;
  int _previewSeq = 0;

  List<BlessingDef> _sourceFilteredBlessings() {
    return switch (_selectedSource) {
      null => BlessingCatalog.all,
      BlessingSource.official => BlessingCatalog.officialBlessings,
      BlessingSource.expanded => BlessingCatalog.expandedBlessings,
    };
  }

  bool _matchesArchetype(BlessingDef def, BlessingArchetype arch) {
    return def.archetype == arch || def.unlockArchetype == arch;
  }

  void _playUltimatePreview(BlessingId id) {
    final ev = UltimateVfxOverlay.previewEventFor(id, seq: ++_previewSeq);
    if (ev == null) return;
    final settings = ref.read(appSettingsProvider);
    if (settings.hapticsEnabled) {
      if (id == BlessingId.sanWeiMoWang || id == BlessingId.moWeiZhiJin) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
    }
    if (settings.sfxEnabled) {
      final sfx = GameSfx.forUltimateBlessing(id) ?? GameSfx.blessingTrigger;
      unawaited(SoundService.instance.play(sfx, enabled: true));
    }
    setState(() => _previewEvent = ev);
  }

  @override
  Widget build(BuildContext context) {
    final animationSpeed = ref.watch(appSettingsProvider).animationSpeed;
    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    // Header (YHMX flat editorial header with yellow active underline tabs)
                    Row(
                      children: [
                        EndfieldButton(
                          label: '返回',
                          icon: Icons.arrow_back,
                          compact: true,
                          backgroundColor: EndfieldColors.dialDark,
                          foregroundColor: Colors.white,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 10),
                        const YhDiagonalStripes(width: 22, height: 10),
                        const SizedBox(width: 6),
                        const Text(
                          '巫术图鉴',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _tabChip(
                                  '巫术祝福 (${BlessingCatalog.officialBlessings.length} + ${BlessingCatalog.expandedBlessings.length})',
                                  0,
                                ),
                                const SizedBox(width: 6),
                                _tabChip('卡包与变化 (11)', 1),
                                const SizedBox(width: 6),
                                _tabChip('附术 (4)', 2),
                              ],
                            ),
                          ),
                        ),
                        if (_tab == 0) ...[
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 165,
                            height: 30,
                            child: TextField(
                              onChanged: (v) =>
                                  setState(() => _query = v.trim()),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: EndfieldColors.ink,
                              ),
                              decoration: const InputDecoration(
                                hintText: '搜索祝福...',
                                hintStyle: TextStyle(
                                  fontSize: 11,
                                  color: EndfieldColors.textMuted,
                                ),
                                isDense: true,
                                filled: true,
                                fillColor: Colors.white,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.zero,
                                  borderSide: BorderSide(
                                    color: EndfieldColors.borderBright,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Source & archetype filter strips
                    if (_tab == 0) ...[
                      Builder(
                        builder: (_) {
                          final sourcePool = _sourceFilteredBlessings();
                          final uniqueSourceCount = sourcePool
                              .map((b) => b.id)
                              .toSet()
                              .length;
                          return Column(
                            children: [
                              SizedBox(
                                height: 26,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  children: [
                                    _filterGroupTag('来源'),
                                    const SizedBox(width: 6),
                                    _sourceFilter(
                                      null,
                                      '全部 (${BlessingCatalog.all.length})',
                                      key: const Key('codex_source_filter_all'),
                                    ),
                                    const SizedBox(width: 6),
                                    _sourceFilter(
                                      BlessingSource.official,
                                      '原版 (${BlessingCatalog.officialBlessings.length})',
                                      key: const Key(
                                        'codex_source_filter_official',
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    _sourceFilter(
                                      BlessingSource.expanded,
                                      '狂想 (${BlessingCatalog.expandedBlessings.length})',
                                      key: const Key(
                                        'codex_source_filter_expanded',
                                      ),
                                      highlightCyan: true,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 26,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  children: [
                                    _filterGroupTag('流派'),
                                    const SizedBox(width: 6),
                                    _archetypeFilter(
                                      null,
                                      '全部流派 ($uniqueSourceCount)',
                                      key: const Key(
                                        'codex_archetype_filter_all',
                                      ),
                                    ),
                                    for (final arch
                                        in BlessingArchetype.values) ...[
                                      const SizedBox(width: 6),
                                      _archetypeFilter(
                                        arch,
                                        '${arch.label} (${sourcePool.where((b) => _matchesArchetype(b, arch)).map((b) => b.id).toSet().length})',
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                    ],

                    Expanded(child: _buildTabContent()),
                  ],
                ),
              ),
              if (_previewEvent != null)
                Positioned.fill(
                  child: GestureDetector(
                    key: const Key('codex_preview_dismiss_barrier'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _previewEvent = null),
                    child: UltimateVfxOverlay(
                      event: _previewEvent,
                      animationSpeed: animationSpeed,
                      resolvedSuit: _previewEvent?.blessingId != null
                          ? UltimateVfxOverlay.previewSuitFor(
                              _previewEvent!.blessingId!,
                            )
                          : null,
                      onCompleted: () {
                        if (mounted) {
                          setState(() => _previewEvent = null);
                        }
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabChip(String label, int index) {
    final active = _tab == index;
    return GestureDetector(
      onTap: () => setState(() => _tab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: active ? EndfieldColors.yellow : EndfieldColors.border,
              width: active ? 4 : 1,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: active ? EndfieldColors.ink : EndfieldColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _filterGroupTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      alignment: Alignment.center,
      color: EndfieldColors.dialDark,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          color: EndfieldColors.dialInk,
        ),
      ),
    );
  }

  Widget _sourceFilter(
    BlessingSource? source,
    String label, {
    Key? key,
    bool highlightCyan = false,
  }) {
    final active = _selectedSource == source;
    final activeBg = highlightCyan
        ? EndfieldColors.cyanInk
        : EndfieldColors.dialDark;
    return GestureDetector(
      key: key,
      onTap: () => setState(() => _selectedSource = source),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeBg : EndfieldColors.bgSubtle,
          border: Border.all(
            color: active ? EndfieldColors.ink : EndfieldColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active
                ? Colors.white
                : (highlightCyan
                      ? EndfieldColors.cyanInk
                      : EndfieldColors.textBody),
          ),
        ),
      ),
    );
  }

  Widget _archetypeFilter(BlessingArchetype? arch, String label, {Key? key}) {
    final active = _selectedArchetype == arch;
    return GestureDetector(
      key: key,
      onTap: () => setState(() => _selectedArchetype = arch),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? EndfieldColors.yellow : EndfieldColors.bgSubtle,
          border: Border.all(
            color: active ? EndfieldColors.ink : EndfieldColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active ? EndfieldColors.ink : EndfieldColors.textBody,
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    if (_tab == 0) {
      final seen = <BlessingId>{};
      final list = <BlessingDef>[];
      for (final b in _sourceFilteredBlessings()) {
        if (_selectedArchetype != null &&
            !_matchesArchetype(b, _selectedArchetype!)) {
          continue;
        }
        if (_query.isNotEmpty &&
            !(b.name.contains(_query) ||
                b.description.contains(_query) ||
                b.synergyHint.contains(_query))) {
          continue;
        }
        if (seen.add(b.id)) {
          list.add(b);
        }
      }

      return GridView.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 265,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.9,
        ),
        itemCount: list.length,
        itemBuilder: (ctx, idx) {
          final def = list[idx];
          final color = EndfieldColors.archetypeColor(def.archetype);
          final hasUltimateVfx = MatchAnimationTimings.isUltimateBlessing(
            def.id,
          );
          return GestureDetector(
            onTap: () => showBlessingDetailDialog(
              ctx,
              def,
              onPreviewUltimateById: _playUltimatePreview,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: def.isSlotlessExtra
                    ? EndfieldColors.dialDark
                    : Colors.white,
                border: Border(
                  top: const BorderSide(color: EndfieldColors.border),
                  left: BorderSide(
                    color: def.isSlotlessExtra ? EndfieldColors.yellow : color,
                    width: 3.5,
                  ),
                  right: const BorderSide(color: EndfieldColors.border),
                  bottom: const BorderSide(
                    color: EndfieldColors.borderBright,
                    width: 1.2,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BlessingIconWidget(
                    id: def.id,
                    size: 38,
                    accentColor: color,
                    isExtra: def.isSlotlessExtra,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                def.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: def.isSlotlessExtra
                                      ? Colors.white
                                      : EndfieldColors.ink,
                                ),
                              ),
                            ),
                            if (def.isExpanded) ...[
                              ReverieBadge(
                                key: ValueKey(
                                  'codex_blessing_reverie_${def.id.name}',
                                ),
                                fontSize: 8.5,
                                horizontalPadding: 4,
                                verticalPadding: 1,
                                onDark: def.isSlotlessExtra,
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (hasUltimateVfx) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                color: EndfieldColors.yellow,
                                child: const Text(
                                  '动效',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              color: def.isSlotlessExtra
                                  ? EndfieldColors.yellow
                                  : EndfieldColors.bgSubtle,
                              child: Text(
                                def.isSlotlessExtra
                                    ? '附加·10金'
                                    : def.archetype.label,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  color: def.isSlotlessExtra
                                      ? EndfieldColors.ink
                                      : EndfieldColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              const descFontSize = 10.5;
                              const descHeight = 1.26;
                              final scaledFontSize = MediaQuery.textScalerOf(
                                context,
                              ).scale(descFontSize);
                              final lineHeight = scaledFontSize * descHeight;
                              final maxLines = lineHeight > 0
                                  ? (constraints.maxHeight / lineHeight)
                                        .floor()
                                        .clamp(1, 10)
                                  : 5;
                              return Text(
                                def.description,
                                maxLines: maxLines,
                                overflow: TextOverflow.ellipsis,
                                strutStyle: const StrutStyle(
                                  fontSize: descFontSize,
                                  height: descHeight,
                                  forceStrutHeight: true,
                                ),
                                style: TextStyle(
                                  fontSize: descFontSize,
                                  color: def.isSlotlessExtra
                                      ? EndfieldColors.dialMuted
                                      : EndfieldColors.textBody,
                                  height: descHeight,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    if (_tab == 1) {
      return Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  color: EndfieldColors.dialDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: const Text(
                    '卡牌包（8种 · 1 金块 · 3 选 1 加入牌库）',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.cyan,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.4,
                        ),
                    itemCount: PackCatalog.allCardPacks.length,
                    itemBuilder: (_, i) {
                      final pack = PackCatalog.allCardPacks[i];
                      return ChamferPanel(
                        color: Colors.white,
                        borderColor: EndfieldColors.borderBright,
                        accentStripeColor: EndfieldColors.cyan,
                        padding: const EdgeInsets.fromLTRB(10, 7, 9, 7),
                        child: Row(
                          children: [
                            PackIconWidget(cardPackType: pack, size: 46),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    pack.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    pack.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: EndfieldColors.textBody,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  color: EndfieldColors.dialDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: const Text(
                    '变化包（3种 · 2 金块 · 7 选 1 改造/删牌）',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.yellow,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.separated(
                    itemCount: PackCatalog.allChangePacks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final ch = PackCatalog.allChangePacks[i];
                      return ChamferPanel(
                        color: Colors.white,
                        borderColor: EndfieldColors.borderBright,
                        accentStripeColor: EndfieldColors.magenta,
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const PackIconWidget(isChange: true, size: 42),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ch.label,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    ch.description,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: EndfieldColors.textBody,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // Tab 2: 4 Enchantments with live PlayingCardWidget specimen previews
    const specimenSpecs = [
      (CardSuit.heart, CardRank.ace),
      (CardSuit.spade, CardRank.seven),
      (CardSuit.diamond, CardRank.ten),
      (CardSuit.club, CardRank.king),
    ];

    return Row(
      children: [
        for (int i = 0; i < PackCatalog.allEnchantments.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Builder(
              builder: (_) {
                final ench = PackCatalog.allEnchantments[i];
                final color = EndfieldColors.enchantmentColor(ench);
                final spec = specimenSpecs[i % specimenSpecs.length];
                final sampleCard = PlayingCard(
                  id: 'codex_ench_${ench.name}',
                  suit: spec.$1,
                  rank: spec.$2,
                  enchantment: ench,
                );
                return ChamferPanel(
                  elevated: true,
                  color: Colors.white,
                  borderColor: EndfieldColors.ink,
                  accentStripeColor: color,
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          EnchantmentIconWidget(
                            enchantment: ench,
                            width: 24,
                            height: 34,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  color: ench.isPermanent
                                      ? EndfieldColors.dialDark
                                      : EndfieldColors.yellow,
                                  child: Text(
                                    ench.isPermanent ? '永久附术' : '一次性附术',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: ench.isPermanent
                                          ? Colors.white
                                          : EndfieldColors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '附术 · ${ench.label}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ench.description,
                        style: const TextStyle(
                          fontSize: 12,
                          color: EndfieldColors.textBody,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Specimen Preview Tray showing live PlayingCardWidget with this enchantment
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: EndfieldColors.bgCanvas,
                            border: Border.all(color: EndfieldColors.border),
                          ),
                          child: LayoutBuilder(
                            builder: (ctx, box) {
                              final cardH = (box.maxHeight * 0.78).clamp(
                                64.0,
                                140.0,
                              );
                              final cardW = cardH * 0.71;
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  const Positioned(
                                    left: 7,
                                    top: 5,
                                    child: Text(
                                      'SPECIMEN // 牌面示例',
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.textMuted,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: PlayingCardWidget(
                                      card: sampleCard,
                                      width: cardW,
                                      height: cardH,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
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
